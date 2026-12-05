library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
------------------------------------------------------------------------------------------------------------------------
-- SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
-- SPDX-License-Identifier: GPL-3.0-or-later
------------------------------------------------------------------------------------------------------------------------
--
use work.TAHX_1_ISA.all;
use work.SOC_TYPES.all;
use work.TB_UTILS.all;
use work.MEMOIRE_XSPI_PKG.all;

        --------------------------------------------------------------------------------
        -- Banc d'un port xSPI avec les PSRAM de reference (modele PSRAM_XSPI_REELLE,
        -- d'apres leurs fiches) : OctalRAM ISSI IS66WVO32M8DBLL sur CS0, AP Memory
        -- APS12808L-3OBM sur CS1. Horloge de 28,7 ns, aller-retour de 15 ns, SAMPLE = 1,
        -- tirage au niveau bas sur RWDS. Formats de CFG2 (S2_XSPI_CONTROLLER, 4 decembre).
        --
        -- Scenarios :
        --   1. OctalRAM, mode indirect (second octet 00h par IND_CMD bit 29) : identifiant
        --      2E93h, CR au RESET F022h, ecriture de CR (LC = 3, latence variable) relue ;
        --   2. OctalRAM, mode memoire : adresse ligne / colonne, second octet 00h,
        --      LATENCE = LC - 1, LAT_VAR et LAT_SUPPL = LC ; ecriture et relecture de lignes
        --      dont les bits A9..A4 varient ; avec et sans rafraichissement (DQSM a 1
        --      pendant l'adresse : 2 LC) ; octets des mots permutes par la memoire, rendus
        --      a l'identique au controleur ;
        --   3. OctalRAM en latence fixe (CR[3] = 1) : LAT_VAR = 0, LATENCE = 2 LC - 1 ;
        --   4. APS, registres de mode : MR0, MR1 (fabricant 0Dh), MR0 = latence fixe
        --      LC = 3, MR4 = WLC 3 ; mode memoire : LATENCE = 2 LC - 1 en lecture,
        --      LAT_ECRITURE = WLC - 1 (LAT_ECR) en ecriture ; sans LAT_ECR, la ligne ecrite
        --      est fausse (raison de CFG2) ;
        --   5. transactions alternees sur les deux PSRAM ;
        --   enfin, aucune erreur vue par les modeles (format, latence, tCSM, tRWR / tCPH,
        --   conflit sur DQS).
        --------------------------------------------------------------------------------

entity T_S2c_XSPI_PSRAM_tb is
end entity;

architecture BANC of T_S2c_XSPI_PSRAM_tb is

   constant PERIODE : time := 28.7 ns;
   constant G_FLASH : natural := 16#3C#;
   constant G_PSRAM : natural := 16#A5#;

   signal clk      : std_logic := '0';
   signal reset    : std_logic := '1';
   signal fin      : boolean := false;

   signal s_req, s_write, s_cs, s_ready, s_rvalid, s_fault : std_logic := '0';
   signal s_addr   : soc_pa_t := ( others => '0' );
   signal s_wdata, s_rdata : word64_t := ( others => '0' );
   signal reg_we   : std_logic := '0';
   signal reg_addr : unsigned( 3 downto 0 ) := "0000";
   signal reg_wdata, reg_rdata : std_logic_vector( 31 downto 0 ) := ( others => '0' );
   signal cs_type  : std_logic_vector( 3 downto 0 );
   signal cs_size  : std_logic_vector( 9 downto 0 );

   signal sclk, rwds, rwds_oe : std_logic;
   signal cs_n     : std_logic_vector( 1 downto 0 );
   signal dq_o, dq_oe : std_logic_vector( 7 downto 0 );
   signal dq_bus   : std_logic_vector( 7 downto 0 );
   signal rwds_bus : std_logic;
   signal coll_p   : std_logic := '0';                          -- PSRAM : rafraichissement en cours
   signal rwds_frc : std_logic := 'Z';                          -- banc : force RWDS (niveau dans ETAT)
   signal flash_8d : std_logic := '0';                          -- forcage du mode octal du modele (inutilise)
   signal t_ar     : time := 15 ns;
   signal coll_a   : std_logic := '0';
   signal err_f, err_p, lec_f, lec_p, ecr_f, ecr_p : natural := 0;
   signal err_i, err_a, lec_i, lec_a, ecr_i, ecr_a : natural := 0;

   function CFG( m8d : std_logic; lat : natural; cmd_l, cmd_e : std_logic_vector( 7 downto 0 );
                 typ : std_logic_vector( 1 downto 0 ); taille : natural; inv : std_logic )
      return std_logic_vector is
      variable v : std_logic_vector( 31 downto 0 ) := ( others => '0' );
   begin
      v( 0 ) := m8d;
      v( 6 downto 1 ) := std_logic_vector( to_unsigned( lat, 6 ) );
      v( 15 downto 8 ) := cmd_l;
      v( 23 downto 16 ) := cmd_e;
      v( 25 downto 24 ) := typ;
      v( 30 downto 26 ) := std_logic_vector( to_unsigned( taille, 5 ) );
      v( 31 ) := inv;
      return v;
   end function;

   -- mot de IND_CMD
   function IND_MOT( code : std_logic_vector( 7 downto 0 ); cs, m8d : std_logic;
                     nadr, att : natural; ecr : std_logic; ndon : natural;
                     inv : std_logic := '0'; rwds : std_logic := '0'; go : std_logic := '1' )
      return std_logic_vector is
      variable v : std_logic_vector( 31 downto 0 ) := ( others => '0' );
   begin
      v( 7 downto 0 ) := code; v( 8 ) := cs; v( 9 ) := m8d;
      v( 12 downto 10 ) := std_logic_vector( to_unsigned( nadr, 3 ) );
      v( 18 downto 13 ) := std_logic_vector( to_unsigned( att, 6 ) );
      v( 19 ) := ecr;
      v( 25 downto 20 ) := std_logic_vector( to_unsigned( ndon, 6 ) );
      v( 26 ) := inv; v( 27 ) := rwds; v( 31 ) := go;
      return v;
   end function;

   -- mot de CFG2 (registres 6, 7)
   function CFG2( lat_ecr : natural; ecr_en, c2 : std_logic; fmt : std_logic_vector( 1 downto 0 );
                  supp : natural; cmd2 : std_logic_vector( 7 downto 0 ) := x"00" )
      return std_logic_vector is
      variable v : std_logic_vector( 31 downto 0 ) := ( others => '0' );
   begin
      v( 5 downto 0 ) := std_logic_vector( to_unsigned( lat_ecr, 6 ) );
      v( 6 ) := ecr_en; v( 7 ) := c2; v( 9 downto 8 ) := fmt;
      v( 15 downto 10 ) := std_logic_vector( to_unsigned( supp, 6 ) );
      v( 23 downto 16 ) := cmd2;
      return v;
   end function;

   function AVEC_C2( m : std_logic_vector( 31 downto 0 ) ) return std_logic_vector is
      variable v : std_logic_vector( 31 downto 0 ) := m;
   begin
      v( 29 ) := '1';
      return v;
   end function;

   function AVEC_LV( m : std_logic_vector( 31 downto 0 ) ) return std_logic_vector is
      variable v : std_logic_vector( 31 downto 0 ) := m;
   begin
      v( 7 ) := '1';                                             -- LAT_VAR (CFG)
      return v;
   end function;

   -- mot attendu : octets MOTIF( graine, a .. a + 7 ), petit-boutiste, memoire de 64 Kio
   function ATTENDU( graine : natural; a : natural ) return word64_t is
      variable w : word64_t;
   begin
      for i in 0 to 7 loop
         w( 8 * i + 7 downto 8 * i ) := MOTIF( graine, ( a + i ) mod 65536 );
      end loop;
      return w;
   end function;

begin

   clk <= not clk after PERIODE / 2 when not fin;

   DUT : entity work.XSPI_PORT
      generic map ( BOOT_G => true )
      port map (
         CLK_i => clk, RESET_i => reset,
         S_REQ_i => s_req, S_WRITE_i => s_write, S_CS_i => s_cs, S_ADDR_i => s_addr,
         S_WDATA_i => s_wdata, S_READY_o => s_ready, S_RVALID_o => s_rvalid,
         S_RDATA_o => s_rdata, S_FAULT_o => s_fault,
         REG_WE_i => reg_we, REG_ADDR_i => reg_addr, REG_WDATA_i => reg_wdata,
         REG_RDATA_o => reg_rdata, CS_TYPE_o => cs_type, CS_SIZE_o => cs_size,
         SCLK_o => sclk, CS_N_o => cs_n, DQ_o => dq_o, DQ_OE_o => dq_oe, DQ_i => dq_bus,
         RWDS_o => rwds, RWDS_OE_o => rwds_oe, RWDS_i => rwds_bus );

   PLOTS : for i in 0 to 7 generate
      dq_bus( i ) <= dq_o( i ) when dq_oe( i ) = '1' else 'Z';
   end generate;
   rwds_bus <= rwds when rwds_oe = '1' else 'Z';
   rwds_bus <= 'L';                                              -- rappel au niveau bas de la carte
   rwds_bus <= 'L';                                             -- tirage au niveau bas de la carte

   OCTALRAM : entity work.PSRAM_XSPI_REELLE
      generic map ( PROFIL_G => "IS66WVO", TAILLE_LOG2_G => 16, GRAINE_G => G_FLASH, NOM_G => "IS66WVO" )
      port map ( SCLK_i => sclk, CS_N_i => cs_n( 0 ), DQ_io => dq_bus, RWDS_io => rwds_bus,
                 COLLISION_i => coll_p, T_AR_i => t_ar,
                 ERREURS_o => err_i, LECTURES_o => lec_i, ECRITURES_o => ecr_i );

   APS : entity work.PSRAM_XSPI_REELLE
      generic map ( PROFIL_G => "APS12808L", TAILLE_LOG2_G => 16, GRAINE_G => G_PSRAM, NOM_G => "APS12808L" )
      port map ( SCLK_i => sclk, CS_N_i => cs_n( 1 ), DQ_io => dq_bus, RWDS_io => rwds_bus,
                 COLLISION_i => coll_a, T_AR_i => t_ar,
                 ERREURS_o => err_a, LECTURES_o => lec_a, ECRITURES_o => ecr_a );

   SCENARIOS : process
      variable c      : tb_counter_t := TB_COUNTER_INIT;
      variable mots   : soc_word_array_t( 0 to 3 );
      variable fautes : std_logic_vector( 0 to 3 );
      variable ncyc   : natural;
      variable ok     : boolean;
      variable wr     : soc_word_array_t( 0 to 3 );

      procedure ECRIRE_REG( a : natural; v : std_logic_vector( 31 downto 0 ) ) is
      begin
         reg_we <= '1'; reg_addr <= to_unsigned( a, 4 ); reg_wdata <= v;
         wait until rising_edge( clk );
         reg_we <= '0';
      end procedure;

      procedure LIRE_REG( a : natural; v : out std_logic_vector( 31 downto 0 ) ) is
      begin
         reg_addr <= to_unsigned( a, 4 );
         wait until rising_edge( clk );
         v := reg_rdata;
      end procedure;

      -- attente de la fin d'une transaction indirecte (bit 1 de ETAT)
      procedure ATTENDRE_IND is
         variable e : std_logic_vector( 31 downto 0 );
      begin
         for i in 1 to 5000 loop
            LIRE_REG( 3, e );
            if e( 1 ) = '0' then
               CHECK( c, cs_n = "11", "fin d'une transaction indirecte : CS# remonte", "11", to_string( cs_n ) );
               return;
            end if;
         end loop;
         CHECK( c, false, "transaction indirecte sans fin" );
      end procedure;

      -- transaction indirecte complete : adresse, commande avec GO, attente
      procedure INDIRECT( mot : std_logic_vector( 31 downto 0 ); adr : natural := 0 ) is
      begin
         ECRIRE_REG( 5, std_logic_vector( to_unsigned( adr, 32 ) ) );
         ECRIRE_REG( 4, mot );
         ATTENDRE_IND;
      end procedure;

      -- une ligne : quatre requetes enchainees, quatre reponses (lecture)
      procedure LIGNE( cs : std_logic; adr : natural; ecrire : boolean;
                       donnees : soc_word_array_t( 0 to 3 ) := ( others => ( others => '0' ) );
                       pause : natural := 0 ) is                 -- cycles sans requete apres chaque mot
         variable acc, nr, n, att : natural := 0;
      begin
         fautes := ( others => 'U' ); mots := ( others => ( others => 'U' ) );
         s_req <= '1'; s_cs <= cs; s_addr <= to_unsigned( adr, 32 );
         s_write <= '1' when ecrire else '0';
         s_wdata <= donnees( 0 );
         loop
            wait until rising_edge( clk );
            n := n + 1;
            if s_req = '1' and s_ready = '1' then
               acc := acc + 1;
               att := pause;
            elsif att > 0 then
               att := att - 1;
            end if;
            if s_rvalid = '1' then
               if nr < 4 then
                  mots( nr ) := s_rdata; fautes( nr ) := s_fault;
                  if acc < nr + 1 then
                     CHECK( c, false, "reponse avant la requete", "", to_string( nr ) );
                  end if;
               else
                  CHECK( c, false, "reponse en trop" );
               end if;
               nr := nr + 1;
            end if;
            if acc < 4 and att > 0 then
               s_req <= '0';
            elsif acc < 4 then
               s_req <= '1';
               s_addr <= to_unsigned( adr + 8 * acc, 32 );
               s_wdata <= donnees( acc );
            else
               s_req <= '0'; s_write <= '0';
            end if;
            exit when ( ecrire and acc = 4 ) or ( not ecrire and nr = 4 );
            if n > 3000 then
               CHECK( c, false, "delai depasse", "4", to_string( nr ) );
               exit;
            end if;
         end loop;
         s_req <= '0'; s_write <= '0';
         ncyc := n;
      end procedure;

      procedure VERIFIER( quoi : string; graine, adr : natural ) is
      begin
         for k in 0 to 3 loop
            CHECK( c, fautes( k ) = '0' and mots( k ) = ATTENDU( graine, adr + 8 * k ),
                   quoi & " mot " & to_string( k ),
                   to_hstring( ATTENDU( graine, adr + 8 * k ) ),
                   to_hstring( mots( k ) ) & " faute " & to_string( fautes( k ) ) );
         end loop;
      end procedure;

      impure function JUSTE( graine, adr : natural ) return boolean is
      begin
         for k in 0 to 3 loop
            if fautes( k ) /= '0' or mots( k ) /= ATTENDU( graine, adr + 8 * k ) then
               return false;
            end if;
         end loop;
         return true;
      end function;

      procedure ATTENDRE_REPOS is
      begin
         for i in 1 to 20 loop
            wait until rising_edge( clk );
         end loop;
      end procedure;

      variable r  : std_logic_vector( 31 downto 0 );
      variable w2 : soc_word_array_t( 0 to 3 );

      procedure LIRE_ECRIRE( quoi : string; cs : std_logic; adr : natural;
                             v : soc_word_array_t( 0 to 3 ) ) is
      begin
         LIGNE( cs, adr, true, v );
         for i in 1 to 300 loop                                  -- fin de l'ecriture
            LIRE_REG( 3, r );
            exit when r( 0 ) = '0';
         end loop;
         LIGNE( cs, adr, false );
         for k in 0 to 3 loop
            CHECK( c, fautes( k ) = '0' and mots( k ) = v( k ), quoi & ", mot " & to_string( k ),
                   to_hstring( v( k ) ), to_hstring( mots( k ) ) );
         end loop;
      end procedure;

      function VAL( g : natural ) return soc_word_array_t is
         variable v : soc_word_array_t( 0 to 3 );
      begin
         for k in 0 to 3 loop
            v( k ) := std_logic_vector( to_unsigned( g * 16#1000# + 16#111# * k, 32 ) )
                      & std_logic_vector( to_unsigned( 16#0F1E2D3C# + 16#01010101# * ( g + k ), 32 ) );
         end loop;
         return v;
      end function;
   begin
      reset <= '1';
      for i in 1 to 4 loop wait until rising_edge( clk ); end loop;
      reset <= '0';
      wait until rising_edge( clk );
      ECRIRE_REG( 1, CFG( '1', 4, x"A0", x"20", "10", 16, '0' ) );            -- CS0 : OctalRAM
      ECRIRE_REG( 6, CFG2( 0, '0', '1', "01", 0 ) );                         -- 00h, ligne / colonne
      LIRE_REG( 6, r );
      CHECK( c, r = x"00000180", "CFG2_CS0 relu", "00000180", to_hstring( r ) );

      ----------------------------------------------------------------- 1
      INDIRECT( AVEC_C2( IND_MOT( x"C0", '0', '1', 4, 4, '0', 2 ) ), 0 );    -- LC = 5 : 4
      LIRE_REG( 8, r );
      CHECK( c, r( 15 downto 0 ) = x"932E", "1 : identifiant de l'OctalRAM (2E93h)", "932E", to_hstring( r( 15 downto 0 ) ) );
      INDIRECT( AVEC_C2( IND_MOT( x"C0", '0', '1', 4, 4, '0', 2 ) ), 16#00040000# );
      LIRE_REG( 8, r );
      CHECK( c, r( 15 downto 0 ) = x"22F0", "1 : CR au RESET (F022h)", "22F0", to_hstring( r( 15 downto 0 ) ) );
      ECRIRE_REG( 8, x"000002F0" );                                         -- CR = F002h : LC = 3
      INDIRECT( AVEC_C2( IND_MOT( x"40", '0', '1', 4, 0, '1', 2 ) ), 16#00040000# );
      INDIRECT( AVEC_C2( IND_MOT( x"C0", '0', '1', 4, 2, '0', 2 ) ), 16#00040000# );
      LIRE_REG( 8, r );
      CHECK( c, r( 15 downto 0 ) = x"02F0", "1 : CR ecrit (F002h), relu avec LC = 3", "02F0", to_hstring( r( 15 downto 0 ) ) );

      ----------------------------------------------------------------- 2
      ECRIRE_REG( 1, AVEC_LV( CFG( '1', 2, x"A0", x"20", "10", 16, '0' ) ) );
      ECRIRE_REG( 6, CFG2( 0, '0', '1', "01", 3 ) );                         -- LAT_SUPPL = LC
      LIRE_ECRIRE( "2 : OctalRAM, ligne 12A0h", '0', 16#12A0#, VAL( 1 ) );
      LIRE_ECRIRE( "2 : OctalRAM, ligne FFE0h", '0', 16#FFE0#, VAL( 2 ) );
      LIRE_ECRIRE( "2 : OctalRAM, ligne 0020h", '0', 16#0020#, VAL( 3 ) );
      LIGNE( '0', 16#12A0#, false );
      CHECK( c, mots = VAL( 1 ), "2 : 12A0h non ecrasee par les lignes voisines" );
      LIGNE( '0', 16#3000#, false );
      CHECK( c, mots( 0 )( 7 downto 0 ) = MOTIF( G_FLASH, 16#3001# )
                and mots( 0 )( 15 downto 8 ) = MOTIF( G_FLASH, 16#3000# ),
             "2 : contenu initial lu octets permutes (Q1 Q0)", "", to_hstring( mots( 0 ) ) );
      coll_p <= '1';
      LIRE_ECRIRE( "2 : OctalRAM, rafraichissement (2 LC)", '0', 16#2340#, VAL( 4 ) );
      LIGNE( '0', 16#12A0#, false );
      CHECK( c, mots = VAL( 1 ), "2 : lecture avec rafraichissement" );
      LIRE_REG( 3, r );
      CHECK( c, to_X01( r( 3 ) ) = '1', "2 : DQSM a 1 pendant l'adresse (ETAT 3)", "1", to_string( r( 3 ) ) );
      coll_p <= '0';
      LIGNE( '0', 16#2340#, false );
      CHECK( c, mots = VAL( 4 ), "2 : relue sans rafraichissement" );

      ----------------------------------------------------------------- 3
      ATTENDRE_REPOS;
      ECRIRE_REG( 8, x"00000AF0" );                                         -- CR = F00Ah : fixe
      INDIRECT( AVEC_C2( IND_MOT( x"40", '0', '1', 4, 0, '1', 2 ) ), 16#00040000# );
      ECRIRE_REG( 1, CFG( '1', 5, x"A0", x"20", "10", 16, '0' ) );           -- 2 LC - 1
      ECRIRE_REG( 6, CFG2( 0, '0', '1', "01", 0 ) );
      LIGNE( '0', 16#2340#, false );
      CHECK( c, mots = VAL( 4 ), "3 : latence fixe, lecture" );
      LIRE_ECRIRE( "3 : latence fixe", '0', 16#4560#, VAL( 5 ) );

      ----------------------------------------------------------------- 4
      INDIRECT( IND_MOT( x"40", '1', '1', 4, 4, '0', 2 ), 0 );               -- MR0 (LC = 5 : 4)
      LIRE_REG( 8, r );
      CHECK( c, r( 15 downto 0 ) = x"0808", "4 : APS, MR0 au RESET", "0808", to_hstring( r( 15 downto 0 ) ) );
      INDIRECT( IND_MOT( x"40", '1', '1', 4, 4, '0', 2 ), 1 );
      LIRE_REG( 8, r );
      CHECK( c, r( 7 downto 0 ) = x"0D", "4 : APS, MR1 (fabricant 0Dh)", "0D", to_hstring( r( 7 downto 0 ) ) );
      ECRIRE_REG( 8, x"00000020" );                                         -- MR0 : fixe, LC = 3
      INDIRECT( IND_MOT( x"C0", '1', '1', 4, 0, '1', 2 ), 0 );
      ECRIRE_REG( 8, x"00000000" );                                         -- MR4 : WLC = 3
      INDIRECT( IND_MOT( x"C0", '1', '1', 4, 0, '1', 2 ), 4 );
      INDIRECT( IND_MOT( x"40", '1', '1', 4, 5, '0', 2 ), 0 );               -- 2 LC - 1
      LIRE_REG( 8, r );
      CHECK( c, r( 7 downto 0 ) = x"20", "4 : APS, MR0 ecrit (latence fixe, LC = 3)", "20", to_hstring( r( 7 downto 0 ) ) );
      ECRIRE_REG( 2, CFG( '1', 5, x"20", x"A0", "10", 16, '0' ) );
      ECRIRE_REG( 7, CFG2( 2, '1', '0', "00", 0 ) );                         -- WLC - 1
      LIRE_ECRIRE( "4 : APS, ligne 0140h", '1', 16#0140#, VAL( 6 ) );
      LIRE_ECRIRE( "4 : APS, ligne 7FE0h", '1', 16#7FE0#, VAL( 7 ) );
      LIGNE( '1', 16#3000#, false );
      VERIFIER( "4 : APS, contenu initial dans l'ordre", G_PSRAM, 16#3000# );
      ECRIRE_REG( 7, CFG2( 0, '0', '0', "00", 0 ) );                         -- sans LAT_ECR
      w2 := VAL( 8 );
      LIGNE( '1', 16#0180#, true, w2 );
      for i in 1 to 300 loop
         LIRE_REG( 3, r );
         exit when r( 0 ) = '0';
      end loop;
      LIGNE( '1', 16#0180#, false );
      CHECK( c, mots /= w2, "4 : APS sans LAT_ECR : ligne ecrite fausse (une seule latence)" );
      ECRIRE_REG( 7, CFG2( 2, '1', '0', "00", 0 ) );

      ----------------------------------------------------------------- 5
      for i in 0 to 3 loop
         w2 := VAL( 9 + i );
         LIGNE( '0', 16#5000# + 32 * i, true, w2 );
         LIGNE( '1', 16#5000# + 32 * i, true, w2 );
      end loop;
      for i in 0 to 3 loop
         LIGNE( '1', 16#5000# + 32 * i, false );
         CHECK( c, mots = VAL( 9 + i ), "5 : APS, alterne " & to_string( i ) );
         LIGNE( '0', 16#5000# + 32 * i, false );
         CHECK( c, mots = VAL( 9 + i ), "5 : OctalRAM, alterne " & to_string( i ) );
      end loop;

      -----------------------------------------------------------------
      ATTENDRE_REPOS;
      CHECK( c, err_i = 0 and err_a = 0, "modeles : aucune erreur", "0 0",
             to_string( err_i ) & " " & to_string( err_a ) );
      report "OctalRAM : " & to_string( lec_i ) & " lectures, " & to_string( ecr_i ) & " ecritures ; APS : "
           & to_string( lec_a ) & " lectures, " & to_string( ecr_a ) & " ecritures";
      fin <= true;
      FINISH( c, "T_S2c_XSPI_PSRAM_tb" );
      wait;
   end process;

end architecture BANC;
