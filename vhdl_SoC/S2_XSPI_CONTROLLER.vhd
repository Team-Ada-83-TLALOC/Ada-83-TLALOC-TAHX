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

        --------------------------------------------------------------------------------
        -- XSPI_CONTROLLER : automate d'un port xSPI (ARCHI_SOC_TAHX.md § 4.1, § 4.3).
        --   Mode memoire : lecture et ecriture d'une ligne, demarrage en SPI 1S-1S-1S
        --   (0x03, adresse sur 3 octets), octal DTR 8D-8D-8D ensuite. Mode indirect :
        --   transaction quelconque composee par le logiciel (identifiant, registre
        --   d'etat, passage en octal, effacement, programmation, registres de PSRAM).
        --
        -- Cote matrice (S_*) : quatre mots de 64 bits consecutifs d'une meme ligne de
        -- 32 octets (garanti par SOC_MATRICE). Lecture : la transaction part au premier
        -- mot ; les trois autres sont acceptes pendant qu'elle se deroule ; chaque mot
        -- est rendu des que ses 8 octets sont arrives (petit-boutiste : l'octet de plus
        -- petite adresse dans les bits 7..0). Ecriture : les quatre mots sont acceptes,
        -- puis ecrits en une rafale (pas de reponse).
        -- Transaction, en creneaux (XSPI_PHY) :
        --   SPI 1S : commande (1 octet), adresse (3 octets, poids fort d'abord), donnees ;
        --   octal  : commande (2 octets : code, puis code ou son complement), adresse
        --            (4 octets), attente (2 x LATENCE creneaux : LATENCE cycles de SCLK),
        --            donnees (32 creneaux) ; en ecriture, RWDS pilote a 0 (masque) sur les
        --            octets de donnees.
        -- Latence variable des PSRAM (21 novembre) : en octal, RWDS est lu au dernier octet
        -- d'adresse (XSPI_PHY, SLOT_PROBE). Si LAT_VAR (CFG bit 7, IND_CMD bit 28) et RWDS
        -- = 1 (rafraichissement en cours, ou PSRAM en latence fixe), l'attente est doublee
        -- (2 x ATTENTE cycles de SCLK). La valeur lue est gardee dans ETAT bit 3, meme sans
        -- LAT_VAR. Le doublement exige une attente d'au moins 2 cycles de SCLK (la valeur
        -- de RWDS arrive trois cycles du coeur apres l'octet d'adresse) : en dessous, il
        -- n'est pas applique. Latence fixe sans RWDS : LAT_VAR = 0 et LATENCE = latence
        -- doublee de la PSRAM.
        -- Adresse envoyee : decalage dans la fenetre de 256 Mio (bits 27..0 de l'adresse
        -- physique).
        -- Selection absente (TYPE = 00) : lecture rendue en faute, ecriture ignoree.
        --
        -- Registres (REG_ADDR : indice de mot de 32 bits) :
        --   0  CTRL     3..0 DIV (SPI 1S : SCLK = CLK / (2 (DIV + 1))), 5..4 SAMPLE (PHY)
        --   1  CFG_CS0  0 MODE_8D, 6..1 LATENCE (cycles de SCLK), 7 LAT_VAR (octal : RWDS
        --               a 1 pendant l'adresse double l'attente), 15..8 CMD_LECTURE,
        --   2  CFG_CS1  23..16 CMD_ECRITURE, 25..24 TYPE (00 absente, 01 flash, 10 PSRAM),
        --               30..26 SIZE (log2 de la taille), 31 CMD_INV (octal : second octet
        --               de commande = complement du premier)
        --   3  ETAT     (lecture seule) 0 port occupe, 1 transaction indirecte demandee
        --               ou en cours, 2 erreur : dernier GO refuse, 3 RWDS lu au dernier
        --               octet d'adresse de la derniere transaction octale, 4 niveau de
        --               RWDS (resynchronise)
        --   4  IND_CMD  7..0 CODE, 8 CS, 9 MODE_8D (1 octal DTR, 0 SPI 1S), 12..10 NADR
        --               (octets d'adresse, 0 a 4), 18..13 ATTENTE (octal : cycles de SCLK ;
        --               SPI : octets de 8 coups d'horloge), 19 ECRITURE (donnees envoyees
        --               depuis le tampon ; 0 : recues dans le tampon), 25..20 NDATA (0 a
        --               32 octets), 26 INV (octal : second octet de commande = complement),
        --               27 RWDS (octal, ecriture : RWDS pilote a 0, masque des PSRAM),
        --               28 LAT_VAR (octal : RWDS a 1 pendant l'adresse double ATTENTE,
        --               ou ajoute LAT_SUPPL de CFG2), 29 CMD2 (octal : second octet de
        --               commande = CFG2[23..16] de la selection), 31 GO (ecrire 1 lance la
        --               transaction)
        --   6, 7        CFG2_CS0, CFG2_CS1 (voir plus bas)
        --   5  IND_ADR  adresse envoyee (ses NADR octets de poids faible, fort d'abord)
        --   8..15       IND_DONNEES : tampon de 32 octets, l'octet 0 dans les bits 7..0 de
        --               IND_DONNEES0 ; a ecrire avant GO, a lire apres la fin (bit 1 de
        --               ETAT a 0) ; ecritures ignorees pendant la transaction
        -- GO est refuse (bit 2 de ETAT) si une transaction indirecte est deja demandee
        -- ou en cours, si NADR > 4 ou NDATA > 32, et en octal si NADR + NDATA est impair
        -- (un octet par front : CS# doit remonter SCLK bas). Une transaction indirecte
        -- part des que le port est libre ; les requetes de la matrice attendent derriere.
        -- Le tampon indirect est distinct de la ligne du mode memoire : un defaut de cache
        -- servi par le meme port entre l'ecriture des donnees et GO ne les ecrase pas.
        -- Pendant un effacement ou une programmation, la flash ne rend pas de donnees : le
        -- code qui les pilote ne s'execute pas depuis cette flash.
        -- Au RESET, port de demarrage (BOOT_G) : CS0 flash de 16 Mio, SPI 1S, 0x03 ;
        -- CS1 absente. Autre port : les deux selections absentes. DIV = 1, SAMPLE = 1.
        -- Formats des PSRAM (4 decembre, NOTE_AVANT_FABRICATION_TAHX.md § 1.7 et 1.8) :
        -- registres CFG2_CS0 / CFG2_CS1 (6, 7), nuls au RESET (comportement ci-dessus) :
        --   5..0   LAT_ECRITURE : attente des ecritures du mode memoire (octal), en cycles
        --          de SCLK, si LAT_ECR (bit 6) ; sinon LATENCE (APS12808L : lecture 2 LC,
        --          ecriture WLC) ;
        --   6      LAT_ECR ;
        --   7      CMD2 : en octal, second octet de commande = CFG2[23..16] au lieu du code
        --          repete ou complemente (OctalRAM ISSI : 00h) ; en mode indirect, IND_CMD
        --          bit 29 fait de meme avec le CFG2 de la selection visee ;
        --   9..8   ADR_FMT : 00 adresse lineaire ; 01 ligne / colonne des OctalRAM ISSI
        --          (octets {0, A24..A18}, {A17..A10}, {A9..A4, 00}, {0000, A3..A0}, A0 = 0) ;
        --          10, 11 reserves (comme 00) ;
        --   15..10 LAT_SUPPL : latence variable, attente ajoutee si RWDS = 1, en cycles de
        --          SCLK ; 0 : ATTENTE (doublement). L'OctalRAM ISSI compte sa latence depuis
        --          l'adresse de ligne : LATENCE = LC - 1 et LAT_SUPPL = LC ;
        --   23..16 octet de CMD2.
        -- Le delai de garde est laisse au logiciel (ARCHI § 4.4, 29 novembre).
        --------------------------------------------------------------------------------

entity XSPI_CONTROLLER is
   generic (
      BOOT_G        : boolean := true                            -- port de demarrage (A)
   );
   port (
      CLK_i         : in  std_logic;
      RESET_i       : in  std_logic;

      -- cote matrice
      S_REQ_i       : in  std_logic;
      S_WRITE_i     : in  std_logic;
      S_CS_i        : in  std_logic;
      S_ADDR_i      : in  soc_pa_t;
      S_WDATA_i     : in  word64_t;
      S_READY_o     : out std_logic;
      S_RVALID_o    : out std_logic;
      S_RDATA_o     : out word64_t;
      S_FAULT_o     : out std_logic;

      -- registres
      REG_WE_i      : in  std_logic;
      REG_ADDR_i    : in  unsigned( 3 downto 0 );
      REG_WDATA_i   : in  std_logic_vector( 31 downto 0 );
      REG_RDATA_o   : out std_logic_vector( 31 downto 0 );

      -- vers le decodeur d'attributs (ARCHI § 2.2)
      CS_TYPE_o     : out std_logic_vector( 3 downto 0 );        -- 1..0 : CS0, 3..2 : CS1
      CS_SIZE_o     : out std_logic_vector( 9 downto 0 );        -- 4..0 : CS0, 9..5 : CS1

      -- vers le PHY
      MODE_8D_o     : out std_logic;
      DIV_o         : out unsigned( 3 downto 0 );
      SAMPLE_o      : out unsigned( 1 downto 0 );
      CS_SEL_o      : out std_logic;
      SLOT_VALID_o  : out std_logic;
      SLOT_KIND_o   : out std_logic_vector( 1 downto 0 );
      SLOT_BYTE_o   : out std_logic_vector( 7 downto 0 );
      SLOT_MASK_o   : out std_logic;
      SLOT_RWDS_o   : out std_logic;
      SLOT_LAST_o   : out std_logic;
      SLOT_PROBE_o  : out std_logic;                             -- lire RWDS a ce creneau
      SLOT_TAKE_i   : in  std_logic;
      RX_VALID_i    : in  std_logic;
      RX_BYTE_i     : in  std_logic_vector( 7 downto 0 );
      PHY_BUSY_i    : in  std_logic;
      PROBE_VALID_i : in  std_logic := '0';
      PROBE_RWDS_i  : in  std_logic := '0';
      RWDS_LEVEL_i  : in  std_logic := '0'
   );
end entity XSPI_CONTROLLER;

architecture RTL of XSPI_CONTROLLER is

   constant K_TX    : std_logic_vector( 1 downto 0 ) := "00";
   constant K_DUMMY : std_logic_vector( 1 downto 0 ) := "01";
   constant K_RX    : std_logic_vector( 1 downto 0 ) := "10";

   type cfg_array_t is array( 0 to 1 ) of std_logic_vector( 31 downto 0 );
   type tampon_t is array( 0 to 7 ) of std_logic_vector( 31 downto 0 );

   function CFG_INIT( cs : natural ) return std_logic_vector is
      variable v : std_logic_vector( 31 downto 0 ) := ( others => '0' );
   begin
      if BOOT_G and cs = 0 then
         v( 15 downto 8 )  := x"03";                             -- lecture SPI
         v( 25 downto 24 ) := "01";                              -- flash
         v( 30 downto 26 ) := std_logic_vector( to_unsigned( 24, 5 ) );   -- 16 Mio
      end if;
      return v;
   end function;

   signal ctrl    : std_logic_vector( 5 downto 0 );
   signal cfg     : cfg_array_t;
   signal cfg2    : cfg_array_t;                                 -- CFG2_CS0, CFG2_CS1 (bits 23..0)

   type etat_t is ( LIBRE, COLLECTE, TRANSFERT, FAUTE );
   signal etat    : etat_t;
   signal ecr     : std_logic;
   signal cs_l    : std_logic;
   signal base    : unsigned( 27 downto 5 );                     -- ligne, dans la fenetre
   signal acc     : natural range 0 to SOC_LINE_WORDS;           -- mots acceptes
   signal ligne   : soc_word_array_t( 0 to SOC_LINE_WORDS - 1 );
   signal nrx     : natural range 0 to 32;                       -- octets recus
   signal rendus  : natural range 0 to SOC_LINE_WORDS;           -- mots rendus
   signal slot    : natural range 0 to 511;                      -- creneau courant
   signal faute_r : std_logic;

   -- mode indirect
   signal ind     : std_logic;                                   -- la transaction en cours est indirecte
   signal ind_cmd : std_logic_vector( 30 downto 0 );
   signal ind_adr : std_logic_vector( 31 downto 0 );
   signal ind_dem : std_logic;                                   -- GO accepte, transaction pas encore partie
   signal ind_err : std_logic;
   signal tampon  : tampon_t;
   signal ind_act : std_logic;
   signal go_ok   : boolean;

   -- parametres de la transaction en cours
   signal c_8d    : std_logic;
   signal c_lat   : natural range 0 to 63;
   signal c_type  : std_logic_vector( 1 downto 0 );
   signal t_cmd   : std_logic_vector( 7 downto 0 );
   signal t_inv   : std_logic;
   signal t_c2    : std_logic;                                   -- second octet = t_cmd2
   signal t_cmd2  : std_logic_vector( 7 downto 0 );
   signal t_sup   : natural range 0 to 127;                      -- attente ajoutee (latence variable)
   signal t_nadr  : natural range 0 to 7;
   signal t_att   : natural range 0 to 127;
   signal t_ndon  : natural range 0 to 63;
   signal t_ecr   : std_logic;                                   -- donnees envoyees
   signal t_rwds  : std_logic;
   signal t_lvar  : std_logic;                                   -- latence variable (RWDS)
   signal t_adr   : std_logic_vector( 31 downto 0 );

   -- latence variable : attente ajoutee (0 ou t_att), sonde en cours, RWDS lu
   signal t_ext   : natural range 0 to 127;
   signal sonde   : std_logic;
   signal rwds_ca : std_logic;

   -- decoupage de la transaction
   signal n_cmd, n_adr, n_att, n_tot : natural range 0 to 511;

   signal pret    : std_logic;
   signal occupe, mot_pret, rvalid : std_logic;

   function CS_IDX( s : std_logic ) return natural is
   begin
      if s = '1' then return 1; else return 0; end if;
   end function;

begin

   CS_TYPE_o <= cfg( 1 )( 25 downto 24 ) & cfg( 0 )( 25 downto 24 );
   CS_SIZE_o <= cfg( 1 )( 30 downto 26 ) & cfg( 0 )( 30 downto 26 );
   DIV_o     <= unsigned( ctrl( 3 downto 0 ) );
   SAMPLE_o  <= unsigned( ctrl( 5 downto 4 ) );
   MODE_8D_o <= c_8d;
   CS_SEL_o  <= cs_l;

   -- transaction indirecte demandee ou en cours, jusqu'a la remontee de CS# (le PHY
   -- emet encore le dernier octet en SPI 1S quand tous les creneaux sont pris)
   ind_act <= ind_dem or ( ind and ( occupe or PHY_BUSY_i ) );

   LECTURE_REG : process( all )
      variable j : natural;
   begin
      REG_RDATA_o <= ( others => '0' );
      j := to_integer( REG_ADDR_i );
      case j is
         when 0      => REG_RDATA_o( 5 downto 0 ) <= ctrl;
         when 1      => REG_RDATA_o <= cfg( 0 );
         when 2      => REG_RDATA_o <= cfg( 1 );
         when 3      => REG_RDATA_o( 4 downto 0 ) <= RWDS_LEVEL_i & rwds_ca & ind_err & ind_act
                                                    & ( PHY_BUSY_i or occupe );
         when 4      => REG_RDATA_o( 30 downto 0 ) <= ind_cmd;
         when 5      => REG_RDATA_o <= ind_adr;
         when 6      => REG_RDATA_o( 23 downto 0 ) <= cfg2( 0 )( 23 downto 0 );
         when 7      => REG_RDATA_o( 23 downto 0 ) <= cfg2( 1 )( 23 downto 0 );
         when 8 to 15 => REG_RDATA_o <= tampon( j - 8 );
         when others => null;
      end case;
   end process;

   -- validite d'une commande indirecte ecrite avec GO
   go_ok <= ind_act = '0'
            and unsigned( REG_WDATA_i( 12 downto 10 ) ) <= 4
            and unsigned( REG_WDATA_i( 25 downto 20 ) ) <= 32
            and ( REG_WDATA_i( 9 ) = '0'
                  or ( REG_WDATA_i( 10 ) xor REG_WDATA_i( 20 ) ) = '0' );   -- NADR + NDATA pair

   -- parametres : selection visee (au premier mot) ou transaction en cours
   c_type <= cfg( CS_IDX( S_CS_i ) )( 25 downto 24 ) when etat = LIBRE else
             cfg( CS_IDX( cs_l ) )( 25 downto 24 );
   c_lat  <= to_integer( unsigned( cfg( CS_IDX( cs_l ) )( 6 downto 1 ) ) );

   PARAMETRES : process( all )
      variable m8d : std_logic;
      variable c2  : std_logic_vector( 31 downto 0 );
      variable off : std_logic_vector( 27 downto 0 );
      variable att : natural range 0 to 127;
   begin
      c2     := cfg2( CS_IDX( cs_l ) );
      t_cmd2 <= c2( 23 downto 16 );
      if ind = '1' then
         m8d    := ind_cmd( 9 );
         t_cmd  <= ind_cmd( 7 downto 0 );
         t_inv  <= ind_cmd( 26 );
         t_c2   <= ind_cmd( 29 ) and m8d;
         t_nadr <= to_integer( unsigned( ind_cmd( 12 downto 10 ) ) );
         if m8d = '1' then
            att := 2 * to_integer( unsigned( ind_cmd( 18 downto 13 ) ) );
         else
            att := to_integer( unsigned( ind_cmd( 18 downto 13 ) ) );
         end if;
         t_att <= att;
         t_ndon <= to_integer( unsigned( ind_cmd( 25 downto 20 ) ) );
         t_ecr  <= ind_cmd( 19 );
         t_rwds <= ind_cmd( 27 ) and m8d;
         t_lvar <= ind_cmd( 28 ) and m8d;
         t_adr  <= ind_adr;
      else
         m8d    := cfg( CS_IDX( cs_l ) )( 0 );
         if ecr = '0' then
            t_cmd <= cfg( CS_IDX( cs_l ) )( 15 downto 8 );
         else
            t_cmd <= cfg( CS_IDX( cs_l ) )( 23 downto 16 );
         end if;
         t_inv  <= cfg( CS_IDX( cs_l ) )( 31 );
         t_c2   <= c2( 7 ) and m8d;
         if m8d = '1' then
            t_nadr <= 4;
            if ecr = '1' and c2( 6 ) = '1' then
               att := 2 * to_integer( unsigned( c2( 5 downto 0 ) ) );
            else
               att := 2 * c_lat;
            end if;
         else
            t_nadr <= 3; att := 0;
         end if;
         t_att  <= att;
         t_ndon <= 32;
         t_ecr  <= ecr;
         t_rwds <= m8d;
         t_lvar <= cfg( CS_IDX( cs_l ) )( 7 ) and m8d;
         off    := std_logic_vector( base ) & "00000";
         if m8d = '1' and c2( 9 downto 8 ) = "01" then           -- ligne / colonne (OctalRAM ISSI)
            t_adr <= '0' & off( 24 downto 18 ) & off( 17 downto 10 )
                     & off( 9 downto 4 ) & "00" & "0000" & off( 3 downto 0 );
         else
            t_adr <= "0000" & off;
         end if;
      end if;
      -- latence variable : attente ajoutee si RWDS = 1 pendant l'adresse
      if unsigned( c2( 15 downto 10 ) ) /= 0 then
         t_sup <= 2 * to_integer( unsigned( c2( 15 downto 10 ) ) );
      else
         t_sup <= att;
      end if;
      c_8d <= m8d;
   end process;

   n_cmd  <= 2 when c_8d = '1' else 1;
   n_adr  <= n_cmd + t_nadr;
   n_att  <= n_adr + t_att + t_ext;
   n_tot  <= n_att + t_ndon;

   -- acceptation des mots (une transaction indirecte demandee passe d'abord)
   pret <= '1' when ( etat = LIBRE and PHY_BUSY_i = '0' and ind_dem = '0' )
                  or ( etat = COLLECTE and acc < SOC_LINE_WORDS )
                  or ( etat = TRANSFERT and ind = '0' and ecr = '0' and acc < SOC_LINE_WORDS )
                  or ( etat = FAUTE and acc < SOC_LINE_WORDS ) else '0';
   S_READY_o <= pret;

   -- creneau courant
   CRENEAU : process( all )
      variable k : natural;
      variable o : natural;
   begin
      SLOT_VALID_o <= '0';
      SLOT_KIND_o  <= K_TX;
      SLOT_BYTE_o  <= ( others => '0' );
      SLOT_MASK_o  <= '1';
      SLOT_RWDS_o  <= '0';
      SLOT_LAST_o  <= '0';
      SLOT_PROBE_o <= '0';
      if etat = TRANSFERT and slot < n_tot then
         SLOT_VALID_o <= '1';
         k := slot;
         if k = n_tot - 1 then SLOT_LAST_o <= '1'; end if;
         if c_8d = '1' and t_nadr > 0 and k = n_adr - 1 then SLOT_PROBE_o <= '1'; end if;
         if k < n_cmd then
            SLOT_BYTE_o <= t_cmd;
            if k = 1 and t_c2 = '1' then
               SLOT_BYTE_o <= t_cmd2;
            elsif k = 1 and t_inv = '1' then
               SLOT_BYTE_o <= not t_cmd;
            end if;
         elsif k < n_adr then
            o := n_adr - 1 - k;                                  -- octet d'adresse, poids fort d'abord
            for i in 0 to 3 loop
               if o = i then
                  SLOT_BYTE_o <= t_adr( 8 * i + 7 downto 8 * i );
               end if;
            end loop;
         elsif k < n_att then
            SLOT_KIND_o <= K_DUMMY;
         else
            o := k - n_att;                                      -- octet de donnees 0..31
            if t_ecr = '1' then
               for i in 0 to 31 loop
                  if o = i then
                     if ind = '1' then
                        SLOT_BYTE_o <= tampon( i / 4 )( 8 * ( i mod 4 ) + 7 downto 8 * ( i mod 4 ) );
                     else
                        SLOT_BYTE_o <= ligne( i / 8 )( 8 * ( i mod 8 ) + 7 downto 8 * ( i mod 8 ) );
                     end if;
                  end if;
               end loop;
               SLOT_MASK_o <= '0';
               SLOT_RWDS_o <= t_rwds;
            else
               SLOT_KIND_o <= K_RX;
            end if;
         end if;
      end if;
   end process;

   -- reponses
   occupe  <= '0' when etat = LIBRE else '1';
   mot_pret <= '1' when etat = TRANSFERT and ind = '0' and ecr = '0' and rendus < acc
                        and 8 * ( rendus + 1 ) <= nrx else '0';
   rvalid  <= faute_r or mot_pret;
   S_RVALID_o <= rvalid;
   S_FAULT_o  <= faute_r;
   S_RDATA_o  <= ligne( rendus ) when etat = TRANSFERT and rendus < SOC_LINE_WORDS else
                 ( others => '0' );

   SEQUENTIEL : process( CLK_i )
      variable j : natural;
   begin
      if rising_edge( CLK_i ) then
         if RESET_i = '1' then
            ctrl <= "010001";                                    -- SAMPLE = 1, DIV = 1
            cfg( 0 ) <= CFG_INIT( 0 );
            cfg( 1 ) <= CFG_INIT( 1 );
            cfg2 <= ( others => ( others => '0' ) );
            etat <= LIBRE; acc <= 0; nrx <= 0; rendus <= 0; slot <= 0;
            ecr <= '0'; cs_l <= '0'; faute_r <= '0';
            ind <= '0'; ind_dem <= '0'; ind_err <= '0';
            t_ext <= 0; sonde <= '0'; rwds_ca <= '0';
            ind_cmd <= ( others => '0' ); ind_adr <= ( others => '0' );
         else
            faute_r <= '0';
            -- latence variable : la sonde part avec le dernier octet d'adresse ; sa valeur
            -- revient trois cycles plus tard, pendant l'attente
            if etat /= TRANSFERT then
               t_ext <= 0; sonde <= '0';
            else
               if SLOT_TAKE_i = '1' and c_8d = '1' and t_nadr > 0 and slot = n_adr - 1 then
                  sonde <= '1';
               end if;
               if PROBE_VALID_i = '1' and sonde = '1' then
                  sonde <= '0';
                  rwds_ca <= PROBE_RWDS_i;
                  if PROBE_RWDS_i = '1' and t_lvar = '1' and t_att >= 4 then
                     t_ext <= t_sup;
                  end if;
               end if;
            end if;
            if REG_WE_i = '1' then
               j := to_integer( REG_ADDR_i );
               case j is
                  when 0      => ctrl <= REG_WDATA_i( 5 downto 0 );
                  when 1      => cfg( 0 ) <= REG_WDATA_i;
                  when 2      => cfg( 1 ) <= REG_WDATA_i;
                  when 6      => cfg2( 0 ) <= x"00" & REG_WDATA_i( 23 downto 0 );
                  when 7      => cfg2( 1 ) <= x"00" & REG_WDATA_i( 23 downto 0 );
                  when 4      =>
                     if ind_act = '0' then
                        ind_cmd <= REG_WDATA_i( 30 downto 0 );
                     end if;
                     ind_err <= '0';
                     if REG_WDATA_i( 31 ) = '1' then
                        if go_ok then
                           ind_dem <= '1';
                        else
                           ind_err <= '1';
                        end if;
                     end if;
                  when 5      =>
                     if ind_act = '0' then ind_adr <= REG_WDATA_i; end if;
                  when 8 to 15 =>
                     if ind_act = '0' then tampon( j - 8 ) <= REG_WDATA_i; end if;
                  when others => null;
               end case;
            end if;

            case etat is
               when LIBRE =>
                  if ind_dem = '1' and PHY_BUSY_i = '0' then
                     ind <= '1'; ind_dem <= '0';
                     cs_l <= ind_cmd( 8 ); ecr <= ind_cmd( 19 );
                     nrx <= 0; slot <= 0;
                     etat <= TRANSFERT;
                  elsif S_REQ_i = '1' and pret = '1' then
                     ind <= '0';
                     cs_l <= S_CS_i; ecr <= S_WRITE_i;
                     base <= S_ADDR_i( 27 downto 5 );
                     acc <= 1; nrx <= 0; rendus <= 0; slot <= 0;
                     ligne( 0 ) <= S_WDATA_i;
                     if c_type = "00" then
                        etat <= FAUTE;
                        faute_r <= not S_WRITE_i;
                     elsif S_WRITE_i = '1' then
                        etat <= COLLECTE;
                     else
                        etat <= TRANSFERT;
                     end if;
                  end if;

               when COLLECTE =>
                  if S_REQ_i = '1' and pret = '1' then
                     ligne( acc ) <= S_WDATA_i;
                     acc <= acc + 1;
                     if acc = SOC_LINE_WORDS - 1 then
                        etat <= TRANSFERT;
                     end if;
                  end if;

               when FAUTE =>
                  if S_REQ_i = '1' and pret = '1' then
                     faute_r <= not ecr;
                     acc <= acc + 1;
                  end if;
                  if acc = SOC_LINE_WORDS and faute_r = '0' then
                     etat <= LIBRE;
                  end if;

               when TRANSFERT =>
                  if ind = '0' and ecr = '0' and S_REQ_i = '1' and pret = '1' then
                     acc <= acc + 1;
                  end if;
                  if SLOT_TAKE_i = '1' then
                     slot <= slot + 1;
                  end if;
                  if RX_VALID_i = '1' and nrx < 32 then
                     for i in 0 to 31 loop
                        if nrx = i then
                           if ind = '1' then
                              tampon( i / 4 )( 8 * ( i mod 4 ) + 7 downto 8 * ( i mod 4 ) ) <= RX_BYTE_i;
                           else
                              ligne( i / 8 )( 8 * ( i mod 8 ) + 7 downto 8 * ( i mod 8 ) ) <= RX_BYTE_i;
                           end if;
                        end if;
                     end loop;
                     nrx <= nrx + 1;
                  end if;
                  if mot_pret = '1' then
                     rendus <= rendus + 1;
                  end if;
                  -- fin : ecriture, tous les creneaux pris ; lecture en mode memoire, quatre
                  -- mots rendus ; lecture indirecte, tous les creneaux pris et NDATA octets recus
                  if ( t_ecr = '1' and slot = n_tot )
                     or ( ind = '0' and ecr = '0' and rendus = SOC_LINE_WORDS )
                     or ( ind = '1' and t_ecr = '0' and slot = n_tot and nrx = t_ndon ) then
                     etat <= LIBRE;
                  end if;
            end case;
         end if;
      end if;
   end process;

end architecture RTL;
