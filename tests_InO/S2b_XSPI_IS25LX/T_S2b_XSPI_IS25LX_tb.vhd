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
        -- Banc d'un port xSPI avec la flash de reference ISSI IS25LX512M (modele
        -- MEMOIRE_XSPI_OCTALE, PROFIL_G = "IS25LX", d'apres sa fiche), SCLK = CLK / 2,
        -- horloge de 28,7 ns, aller-retour de 15 ns (budget d'E/S, SAMPLE = 1).
        -- Rien sur CS1 ; tirages au niveau haut sur DQ, au niveau bas sur RWDS (carte).
        --
        -- Scenarios :
        --   1. apres RESET : lecture d'une ligne en SPI 1S (03, 3 octets d'adresse) ;
        --   2. mode indirect en SPI : identifiant 9D 5A 1A (9F), etat (05), VCR (85,
        --      8 cycles d'attente) ;
        --   3. configuration par 06 + 81 : 6 cycles d'attente (VCR[1]), puis octal DDR
        --      avec DQS (VCR[0] = E7h) ;
        --   4. mode memoire en octal : FD puis CC, commande repetee (CMD_INV = 0), 6 cycles ;
        --      RWDS vu a 0 au dernier octet d'adresse (DQS tire a 0 par la flash) ;
        --   5. mode indirect en octal : 9F et 05 sans adresse, 85 avec, 8 cycles d'attente ;
        --   6. effacement de 4 Kio (21), attente de WIP (05), programmation de 32 octets
        --      (12), relue en mode memoire ;
        --   7. memoire debranchee (CS1 declaree PSRAM, rien sur le bus) : lecture et
        --      ecriture d'une ligne terminees (pas de blocage), octets lus = FFh ;
        --      registre d'etat lu FFh (WIP a 1 : la garde est au logiciel) ;
        --   8. transactions enchainees (indirect puis ligne) : ecart minimal de CS# haut,
        --      compare a tSHSL = 12 ns (IS25LX) et tCPH = 18 ns (APS12808L) ;
        --   enfin, aucune erreur de protocole vue par le modele.
        --------------------------------------------------------------------------------

entity T_S2b_XSPI_IS25LX_tb is
end entity;

architecture BANC of T_S2b_XSPI_IS25LX_tb is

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
   signal err_f, err_p, lec_f, lec_p, ecr_f, ecr_p : natural := 0;
   type temps_t is array( 0 to 1 ) of time;
   signal cs_haut_min : temps_t := ( others => 1 ms );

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

   dq_bus <= ( others => 'H' );                                 -- tirages au niveau haut de la carte

   FLASH : entity work.MEMOIRE_XSPI_OCTALE
      generic map ( PROFIL_G => "IS25LX", ID_G => x"9D5A1A", TAILLE_LOG2_G => 16,
                    GRAINE_G => G_FLASH, NOM_G => "IS25LX" )
      port map ( SCLK_i => sclk, CS_N_i => cs_n( 0 ), DQ_io => dq_bus, RWDS_io => rwds_bus,
                 MODE_8D_i => '0', T_AR_i => t_ar,
                 ERREURS_o => err_f, LECTURES_o => lec_f, ECRITURES_o => ecr_f );
   -- CS1 : rien n'est branche (memoire debranchee, § 2.4 de la note avant fabrication)

   -- ecart minimal de CS# haut entre deux transactions, par selection
   ECARTS : for k in 0 to 1 generate
      process
         variable t_haut : time := 0 ns;
         variable vu     : boolean := false;
      begin
         wait until reset = '0';
         loop
            wait on cs_n( k );
            if cs_n( k ) = '1' then
               t_haut := now; vu := true;
            elsif cs_n( k ) = '0' and vu then
               if now - t_haut < cs_haut_min( k ) then cs_haut_min( k ) <= now - t_haut; end if;
            end if;
         end loop;
      end process;
   end generate;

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

      variable r : std_logic_vector( 31 downto 0 );
      variable n : natural;
   begin
      reset <= '1';
      for i in 1 to 4 loop wait until rising_edge( clk ); end loop;
      reset <= '0';
      wait until rising_edge( clk );

      ----------------------------------------------------------------- 1
      LIGNE( '0', 16#100#, false );
      VERIFIER( "1 : SPI 1S (03) apres RESET", G_FLASH, 16#100# );

      ----------------------------------------------------------------- 2
      INDIRECT( IND_MOT( x"9F", '0', '0', 0, 0, '0', 3 ) );
      LIRE_REG( 8, r );
      CHECK( c, r( 23 downto 0 ) = x"1A5A9D", "2 : identifiant (9F) : 9D 5A 1A", "1A5A9D", to_hstring( r( 23 downto 0 ) ) );
      INDIRECT( IND_MOT( x"05", '0', '0', 0, 0, '0', 1 ) );
      LIRE_REG( 8, r );
      CHECK( c, r( 7 downto 0 ) = x"00", "2 : etat apres RESET", "00", to_hstring( r( 7 downto 0 ) ) );
      INDIRECT( IND_MOT( x"85", '0', '0', 3, 1, '0', 1 ), 0 );
      LIRE_REG( 8, r );
      CHECK( c, r( 7 downto 0 ) = x"FF", "2 : VCR[0] au RESET (SPI)", "FF", to_hstring( r( 7 downto 0 ) ) );
      INDIRECT( IND_MOT( x"85", '0', '0', 3, 1, '0', 1 ), 1 );
      LIRE_REG( 8, r );
      CHECK( c, r( 7 downto 0 ) = x"1F", "2 : VCR[1] au RESET", "1F", to_hstring( r( 7 downto 0 ) ) );

      ----------------------------------------------------------------- 3
      INDIRECT( IND_MOT( x"06", '0', '0', 0, 0, '0', 0 ) );
      ECRIRE_REG( 8, x"00000006" );
      INDIRECT( IND_MOT( x"81", '0', '0', 3, 0, '1', 1 ), 1 );            -- 6 cycles d'attente
      INDIRECT( IND_MOT( x"85", '0', '0', 3, 1, '0', 1 ), 1 );
      LIRE_REG( 8, r );
      CHECK( c, r( 7 downto 0 ) = x"06", "3 : VCR[1] = 6 cycles d'attente", "06", to_hstring( r( 7 downto 0 ) ) );
      INDIRECT( IND_MOT( x"06", '0', '0', 0, 0, '0', 0 ) );
      ECRIRE_REG( 8, x"000000E7" );
      INDIRECT( IND_MOT( x"81", '0', '0', 3, 0, '1', 1 ), 0 );            -- octal DDR avec DQS
      CHECK( c, err_f = 0, "3 : passage en octal DDR accepte par la flash", "0", to_string( err_f ) );

      ----------------------------------------------------------------- 4
      ATTENDRE_REPOS;
      ECRIRE_REG( 1, CFG( '1', 6, x"FD", x"00", "01", 26, '0' ) );
      LIGNE( '0', 16#2A0#, false );
      VERIFIER( "4 : octal DDR, FD", G_FLASH, 16#2A0# );
      report "IS25LX, octal DDR, 6 cycles d'attente : ligne lue en " & to_string( ncyc ) & " cycles";
      LIRE_REG( 3, r );
      CHECK( c, to_X01( r( 3 ) ) = '0', "4 : RWDS (DQS de la flash) a 0 au dernier octet d'adresse",
             "0", to_string( r( 3 ) ) );
      ECRIRE_REG( 1, CFG( '1', 6, x"CC", x"00", "01", 26, '0' ) );
      LIGNE( '0', 16#3FE0#, false );
      VERIFIER( "4 : octal DDR, CC", G_FLASH, 16#3FE0# );

      ----------------------------------------------------------------- 5
      INDIRECT( IND_MOT( x"9F", '0', '1', 0, 8, '0', 4 ) );
      LIRE_REG( 8, r );
      CHECK( c, r = x"9D1A5A9D", "5 : identifiant en octal (9F, 8 cycles)", "9D1A5A9D", to_hstring( r ) );
      INDIRECT( IND_MOT( x"05", '0', '1', 0, 8, '0', 2 ) );
      LIRE_REG( 8, r );
      CHECK( c, r( 15 downto 0 ) = x"0000", "5 : etat en octal, lu deux fois", "0000", to_hstring( r( 15 downto 0 ) ) );
      INDIRECT( IND_MOT( x"85", '0', '1', 4, 8, '0', 2 ), 0 );
      LIRE_REG( 8, r );
      CHECK( c, r( 15 downto 0 ) = x"E7E7", "5 : VCR[0] en octal", "E7E7", to_hstring( r( 15 downto 0 ) ) );

      ----------------------------------------------------------------- 6
      INDIRECT( IND_MOT( x"06", '0', '1', 0, 0, '0', 0 ) );
      INDIRECT( IND_MOT( x"21", '0', '1', 4, 0, '0', 0 ), 16#1000# );
      n := 0;
      loop
         INDIRECT( IND_MOT( x"05", '0', '1', 0, 8, '0', 2 ) );
         LIRE_REG( 8, r );
         n := n + 1;
         exit when r( 0 ) = '0' or n > 10;
      end loop;
      CHECK( c, n = 4, "6 : WIP apres effacement", "4", to_string( n ) );
      INDIRECT( IND_MOT( x"06", '0', '1', 0, 0, '0', 0 ) );
      for k in 0 to 7 loop
         ECRIRE_REG( 8 + k, std_logic_vector( to_unsigned( 16#01020304# * ( k + 1 ) + 16#10# * k, 32 ) ) );
      end loop;
      INDIRECT( IND_MOT( x"12", '0', '1', 4, 0, '1', 32 ), 16#1000# );
      n := 0;
      loop
         INDIRECT( IND_MOT( x"05", '0', '1', 0, 8, '0', 2 ) );
         LIRE_REG( 8, r );
         n := n + 1;
         exit when r( 0 ) = '0' or n > 10;
      end loop;
      CHECK( c, n = 4, "6 : WIP apres programmation", "4", to_string( n ) );
      LIGNE( '0', 16#1000#, false );
      for k in 0 to 3 loop
         CHECK( c, fautes( k ) = '0' and mots( k ) =
                   std_logic_vector( to_unsigned( 16#01020304# * ( 2 * k + 2 ) + 16#10# * ( 2 * k + 1 ), 32 ) )
                 & std_logic_vector( to_unsigned( 16#01020304# * ( 2 * k + 1 ) + 16#10# * ( 2 * k ), 32 ) ),
                "6 : ligne programmee, mot " & to_string( k ), "", to_hstring( mots( k ) ) );
      end loop;
      LIGNE( '0', 16#1020#, false );
      CHECK( c, mots = ( 0 to 3 => x"FFFFFFFFFFFFFFFF" ), "6 : ligne suivante effacee" );

      ----------------------------------------------------------------- 7
      ECRIRE_REG( 2, CFG( '1', 6, x"20", x"A0", "10", 24, '0' ) );
      LIGNE( '1', 16#400#, false );
      CHECK( c, fautes = "0000" and to_X01( mots( 0 ) ) = x"FFFFFFFFFFFFFFFF" and to_X01( mots( 3 ) ) = x"FFFFFFFFFFFFFFFF",
             "7 : debranchee : lecture terminee, octets FFh", "", to_hstring( mots( 0 ) ) );
      wr := ( x"0123456789ABCDEF", x"FEDCBA9876543210", x"DEADBEEFCAFEF00D", x"0F1E2D3C4B5A6978" );
      LIGNE( '1', 16#400#, true, wr );
      for i in 1 to 200 loop                                     -- fin de l'ecriture
         LIRE_REG( 3, r );
         exit when r( 0 ) = '0';
      end loop;
      CHECK( c, r( 0 ) = '0', "7 : debranchee : ecriture terminee, port libre", "0", to_string( r( 0 ) ) );
      INDIRECT( IND_MOT( x"05", '1', '1', 0, 8, '0', 2 ) );
      LIRE_REG( 8, r );
      CHECK( c, to_X01( r( 15 downto 0 ) ) = x"FFFF", "7 : debranchee : etat lu FFh (WIP a 1, garde logicielle)",
             "FFFF", to_hstring( r( 15 downto 0 ) ) );
      LIGNE( '0', 16#2A0#, false );
      VERIFIER( "7 : flash toujours lue apres la selection debranchee", G_FLASH, 16#2A0# );

      ----------------------------------------------------------------- 8
      for i in 0 to 3 loop
         ECRIRE_REG( 4, IND_MOT( x"05", '0', '1', 0, 8, '0', 2, '0', '0', '1' ) );
         LIGNE( '0', 16#3000# + 32 * i, false );
         VERIFIER( "8 : ligne derriere une transaction indirecte " & to_string( i ), G_FLASH, 16#3000# + 32 * i );
         ATTENDRE_IND;
      end loop;
      report "ecart minimal de CS0# haut entre deux transactions : " & time'image( cs_haut_min( 0 ) );
      CHECK( c, cs_haut_min( 0 ) >= 12 ns, "8 : CS0# haut >= tSHSL de l'IS25LX (12 ns)",
             ">= 12 ns", time'image( cs_haut_min( 0 ) ) );
      CHECK( c, cs_haut_min( 0 ) >= 18 ns, "8 : CS# haut >= tCPH de l'APS12808L (18 ns)",
             ">= 18 ns", time'image( cs_haut_min( 0 ) ) );
      if cs_haut_min( 0 ) < 36 ns then
         report "CS# haut sous les 36 ns de tRWR de l'OctalRAM ISSI : " & time'image( cs_haut_min( 0 ) );
      end if;

      -----------------------------------------------------------------
      ATTENDRE_REPOS;
      CHECK( c, err_f = 0, "modele IS25LX : aucune erreur de protocole", "0", to_string( err_f ) );
      report "lectures " & to_string( lec_f ) & ", programmations / effacements " & to_string( ecr_f );
      fin <= true;
      FINISH( c, "T_S2b_XSPI_IS25LX_tb" );
      wait;
   end process;

end architecture BANC;
