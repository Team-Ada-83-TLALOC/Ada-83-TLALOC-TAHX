library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
------------------------------------------------------------------------------------------------------------------------
-- SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
-- SPDX-License-Identifier: GPL-3.0-or-later
------------------------------------------------------------------------------------------------------------------------
--
        --------------------------------------------------------------------------------
        -- Modele comportemental des PSRAM octales de reference (4 decembre), pour les
        -- bancs. Non synthetisable. Octal DDR seulement : un octet par front de SCLK
        -- apres la chute de CS#. Fronts numerotes f = 0, 1, ... ; le front montant du
        -- cycle c (c >= 1) est f = 2 (c - 1). Sortie : l'octet du front f est valide de
        -- f + T_AR_i au front suivant + T_AR_i ('X' 2 ns avant), comme MEMOIRE_XSPI_OCTALE.
        --
        -- PROFIL_G = "IS66WVO" : OctalRAM ISSI IS66WVO32M8DBLL (fiche Rev. A3, 16/05/2024,
        -- tableaux 4.1, 4.2, 6.1 a 6.8, figures 5.1 a 6.2).
        --   f 0 : commande ; A0 / 80 lecture (continue / enroulee), 20 / 00 ecriture,
        --         C0 / E0 lecture de registre, 40 / 60 ecriture de registre ;
        --   f 1 : 00h (sinon erreur) ;
        --   f 2..5 : {0, RA14..RA8}, {RA7..RA0}, {CA9..CA4, 0, 0}, {0000, CA3..CA0} ; bits
        --         reserves non nuls ou CA0 = 1 : erreur. Adresse d'octet = RA & CA.
        --         Registres : RA = 0 identifiant (2E93h, 3 V), RA = 4 configuration CR.
        --   Latence comptee depuis l'adresse de ligne (« starts once RA[7:0] is
        --   captured ») : premier octet de donnees au front montant du cycle 3 + L, soit
        --   f = 4 + 2 L ; L = LC (CR[7:4] : 0 -> 3 ... 5 -> 8 cycles), ou 2 LC si
        --   rafraichissement (COLLISION_i a la chute de CS#) ou latence fixe (CR[3] = 1).
        --   Ecriture de registre : 0 latence (f = 6). CR au RESET : F022h (LC = 5,
        --   latence variable, rafale de 32 octets, sans pre-cycle de DQSM).
        --   DQSM : pilote pendant la commande et l'adresse (1 si latence doublee) ; en
        --   lecture, 0 pendant l'attente puis bascule avec les donnees ; en ecriture,
        --   relache apres l'adresse (masque pilote par le controleur : 1 = octet masque).
        --   Octets d'un mot de 16 bits permutes (Q1 Q0 Q3 Q2) en lecture comme en
        --   ecriture : sans effet pour le controleur ; registres : bits 15..8 d'abord.
        --   tCSM 4 us (CS# bas au plus), tRWR 36 ns (CS# haut au moins).
        --
        -- PROFIL_G = "APS12808L" : AP Memory APS12808L-3OBM (fiche rev. 1.1b, figures 5, 7
        -- a 11, relue par ChatGPT le 29 novembre ; a confirmer sur la fiche).
        --   f 0 : commande ; 00 / 20 lecture (enroulee / lineaire), 80 / A0 ecriture,
        --         40 lecture, C0 ecriture d'un registre de mode (MR, adresse = octet A0) ;
        --   f 1 : ignore ; f 2..5 : adresse lineaire d'octet (A3 inutilise), paire.
        --   Latence comptee depuis le cycle 3 : premier octet au front montant du cycle
        --   3 + L (f = 4 + 2 L). Lecture : L = 2 LC en latence fixe (MR0[5] = 1), LC ou 2 LC
        --   (rafraichissement) en latence variable, ce que le controleur ne sait pas
        --   suivre ; LC = 3, 4, 5 (MR0[4:2] = 000, 001, 010). Ecriture : L = WLC
        --   (MR4[7:5] = 000 -> 3, 100 -> 4, 010 -> 5 ; autres reserves). Ecriture d'un MR :
        --   0 latence (f = 6, a confirmer). MR au RESET : MR0 = 08h (LC = 5, latence
        --   variable), MR4 = 40h (WLC = 5).
        --   DQS : en lecture, pilote a 0 des le cycle 3 (f = 4), puis bascule avec les
        --   donnees ; en ecriture, masque d'entree (1 = octet masque). Octets dans l'ordre.
        --   tCEM 8 us, tCPH 18 ns.
        --
        -- Erreurs (ERREURS_o) : commande inconnue, octet ou bits reserves, latence
        -- reservee, CS# bas trop long ou haut trop court, conflit sur DQS, ecriture d'un
        -- nombre impair d'octets.
        --------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.MEMOIRE_XSPI_PKG.all;

entity PSRAM_XSPI_REELLE is
   generic (
      PROFIL_G      : string  := "IS66WVO";                     -- "IS66WVO" ou "APS12808L"
      TAILLE_LOG2_G : natural := 16;
      GRAINE_G      : natural := 0;
      NOM_G         : string  := "psram"
   );
   port (
      SCLK_i       : in    std_logic;
      CS_N_i       : in    std_logic;
      DQ_io        : inout std_logic_vector( 7 downto 0 ) := ( others => 'Z' );
      RWDS_io      : inout std_logic := 'Z';
      COLLISION_i  : in    std_logic := '0';                     -- rafraichissement en cours
      T_AR_i       : in    time;
      ERREURS_o    : out   natural := 0;
      LECTURES_o   : out   natural := 0;
      ECRITURES_o  : out   natural := 0
   );
end entity;

architecture MODELE of PSRAM_XSPI_REELLE is
begin

   process
      constant ISSI   : boolean := PROFIL_G = "IS66WVO";
      constant TAILLE : natural := 2 ** TAILLE_LOG2_G;
      constant T_CSM  : time := 4 us * boolean'pos( ISSI ) + 8 us * boolean'pos( not ISSI );
      type mem_t is array( 0 to TAILLE - 1 ) of std_logic_vector( 7 downto 0 );
      type genre_t is ( LECTURE, ECRITURE, REG_LECTURE, REG_ECRITURE, INVALIDE );
      variable mem     : mem_t;
      variable f, deb  : natural;
      variable b, cmd  : std_logic_vector( 7 downto 0 );
      variable ab      : std_logic_vector( 31 downto 0 );        -- octets d'adresse recus
      variable adr     : natural;                                -- adresse d'octet
      variable genre   : genre_t;
      variable lc, l   : natural;
      variable double  : boolean;
      variable dqs_ca  : std_logic;
      variable cr      : std_logic_vector( 15 downto 0 ) := x"F022";
      variable mr0     : std_logic_vector( 7 downto 0 ) := x"08";
      variable mr4     : std_logic_vector( 7 downto 0 ) := x"40";
      variable reg_n   : std_logic_vector( 15 downto 0 );
      variable nerr, nl, ne : natural := 0;
      variable th      : time;
      variable t_bas   : time;
      variable t_haut  : time := 0 ns;
      variable vu_haut : boolean := false;
      variable dqs_pil : boolean;                                -- la PSRAM pilote DQS

      procedure ERREUR( m : string ) is
      begin
         report NOM_G & " : " & m severity error;
         nerr := nerr + 1;
         ERREURS_o <= nerr;
      end procedure;

      procedure SORTIE( v : std_logic_vector( 7 downto 0 ); dqs : std_logic ) is
      begin
         if T_AR_i > 2 ns then th := T_AR_i - 2 ns; else th := 0 ns; end if;
         DQ_io   <= transport ( others => 'X' ) after th, v after T_AR_i;
         RWDS_io <= transport 'X' after th, dqs after T_AR_i;
      end procedure;

      impure function MR( a : natural ) return std_logic_vector is
      begin
         case a is
            when 0      => return mr0;
            when 1      => return x"0D";                         -- fabricant (AP Memory)
            when 4      => return mr4;
            when others => return x"00";
         end case;
      end function;

      -- octet de donnees numero d de la transaction (lecture)
      impure function OCTET( d : natural ) return std_logic_vector is
         variable r : std_logic_vector( 15 downto 0 );
      begin
         if genre = LECTURE then
            if ISSI then
               return mem( ( adr + ( d / 2 ) * 2 + 1 - ( d mod 2 ) ) mod TAILLE );   -- Q1 Q0 Q3 Q2
            else
               return mem( ( adr + d ) mod TAILLE );
            end if;
         end if;
         if ISSI then                                            -- registre : 15..8 d'abord
            if ab( 23 downto 16 ) = x"04" then r := cr; else r := x"2E93"; end if;
            if d mod 2 = 0 then return r( 15 downto 8 ); else return r( 7 downto 0 ); end if;
         end if;
         return MR( adr mod 256 );
      end function;

   begin
      for a in 0 to TAILLE - 1 loop
         mem( a ) := MOTIF( GRAINE_G, a );
      end loop;

      loop
         wait until falling_edge( CS_N_i );
         t_bas := now;
         if vu_haut and now - t_haut < 36 ns and ISSI then
            ERREUR( "CS# haut " & time'image( now - t_haut ) & " < tRWR (36 ns)" );
         elsif vu_haut and now - t_haut < 18 ns then
            ERREUR( "CS# haut " & time'image( now - t_haut ) & " < tCPH (18 ns)" );
         end if;
         if SCLK_i /= '0' then
            ERREUR( "SCLK non au repos a la chute de CS#" );
         end if;
         f := 0; genre := INVALIDE; ab := ( others => '0' ); dqs_pil := false;
         -- latence de la transaction
         if ISSI then
            lc := 3 + to_integer( unsigned( cr( 7 downto 4 ) ) );
            if unsigned( cr( 7 downto 4 ) ) > 5 then ERREUR( "CR : latence reservee" ); end if;
            if cr( 8 ) = '1' then ERREUR( "CR : pre-cycle de DQSM non modelise" ); end if;
            double := cr( 3 ) = '1' or COLLISION_i = '1';
            if double then dqs_ca := '1'; else dqs_ca := '0'; end if;
            RWDS_io <= transport dqs_ca after T_AR_i;            -- DQSM pendant l'adresse
            dqs_pil := true;
         else
            case mr0( 4 downto 2 ) is
               when "000"  => lc := 3;
               when "001"  => lc := 4;
               when "010"  => lc := 5;
               when others => lc := 5; ERREUR( "MR0 : latence reservee" );
            end case;
            double := mr0( 5 ) = '1' or COLLISION_i = '1';
         end if;

         loop
            wait on SCLK_i, CS_N_i;
            exit when CS_N_i /= '0';
            next when not SCLK_i'event;
            if dqs_pil and to_X01( RWDS_io ) = 'X' then
               ERREUR( "conflit sur DQS au front " & integer'image( f ) );
            end if;
            b := DQ_io;
            if f = 0 then
               cmd := b;
               case b is
                  when x"A0" | x"80" =>
                     if ISSI then genre := LECTURE; end if;
                  when x"20" =>
                     if ISSI then genre := ECRITURE; else genre := LECTURE; end if;
                  when x"00" =>
                     if ISSI then genre := ECRITURE; else genre := LECTURE; end if;
                  when x"C0" | x"E0" =>
                     if ISSI then genre := REG_LECTURE;
                     elsif b = x"C0" then genre := REG_ECRITURE; end if;
                  when x"40" | x"60" =>
                     if ISSI then genre := REG_ECRITURE;
                     elsif b = x"40" then genre := REG_LECTURE; end if;
                  when others => null;
               end case;
               if not ISSI and ( b = x"80" or b = x"A0" ) then genre := ECRITURE; end if;
               if genre = INVALIDE then
                  ERREUR( "commande inconnue " & to_hstring( b ) );
               end if;
            elsif f = 1 then
               if ISSI and b /= x"00" then
                  ERREUR( "second octet de commande " & to_hstring( b ) & " (00h attendu)" );
               end if;
            elsif f <= 5 then
               ab( 8 * ( 5 - f ) + 7 downto 8 * ( 5 - f ) ) := b;
               if f = 5 then
                  if ISSI then
                     if ab( 31 ) /= '0' or ab( 9 downto 8 ) /= "00" or ab( 7 downto 4 ) /= "0000" then
                        ERREUR( "bits reserves de l'adresse non nuls : " & to_hstring( ab ) );
                     end if;
                     if ab( 0 ) /= '0' then ERREUR( "CA0 = 1" ); end if;
                     adr := to_integer( unsigned( ab( 30 downto 16 ) ) ) * 1024
                            + to_integer( unsigned( ab( 15 downto 10 ) ) ) * 16
                            + to_integer( unsigned( ab( 3 downto 0 ) ) );
                  else
                     if ab( 0 ) /= '0' and ( genre = LECTURE or genre = ECRITURE ) then
                        ERREUR( "adresse impaire" );
                     end if;
                     adr := to_integer( unsigned( ab( 23 downto 0 ) ) );
                  end if;
                  adr := adr mod TAILLE;
                  -- premier front de donnees
                  case genre is
                     when REG_ECRITURE => l := 0;
                     when ECRITURE =>
                        if ISSI then
                           if double then l := 2 * lc; else l := lc; end if;
                        else
                           case mr4( 7 downto 5 ) is
                              when "000"  => l := 3;
                              when "100"  => l := 4;
                              when "010"  => l := 5;
                              when others => l := 5; ERREUR( "MR4 : latence d'ecriture reservee" );
                           end case;
                        end if;
                     when others =>
                        if double then l := 2 * lc; else l := lc; end if;
                  end case;
                  if l = 0 then deb := 6; else deb := 4 + 2 * l; end if;
                  if genre = LECTURE then nl := nl + 1; LECTURES_o <= nl; end if;
               end if;
               if not ISSI and f = 4 and ( genre = LECTURE or genre = REG_LECTURE ) then
                  RWDS_io <= transport '0' after T_AR_i;         -- DQS a 0 des le cycle 3
                  dqs_pil := true;
               end if;
            end if;
            -- OctalRAM : DQSM tenu pendant toute l'adresse (fenetre du front 5), puis
            -- relache (ecriture) ou a 0 pendant l'attente (lecture)
            if ISSI and f = 6 then
               if genre = ECRITURE or genre = REG_ECRITURE then
                  RWDS_io <= transport 'Z' after T_AR_i;
                  dqs_pil := false;
               else
                  RWDS_io <= transport '0' after T_AR_i;
               end if;
            end if;
            -- donnees
            if f >= 6 and f >= deb then
               case genre is
                  when LECTURE | REG_LECTURE =>
                     if ( f - deb ) mod 2 = 0 then SORTIE( OCTET( f - deb ), '1' );
                     else SORTIE( OCTET( f - deb ), '0' ); end if;
                  when ECRITURE =>
                     if to_X01( RWDS_io ) = '0' then
                        if ISSI then
                           mem( ( adr + ( ( f - deb ) / 2 ) * 2 + 1 - ( ( f - deb ) mod 2 ) ) mod TAILLE ) := b;
                        else
                           mem( ( adr + f - deb ) mod TAILLE ) := b;
                        end if;
                     elsif to_X01( RWDS_io ) /= '1' then
                        ERREUR( "masque indefini au front " & integer'image( f ) );
                     end if;
                  when REG_ECRITURE =>
                     if f - deb = 0 then reg_n( 15 downto 8 ) := b;
                     elsif f - deb = 1 then reg_n( 7 downto 0 ) := b; end if;
                  when others => null;
               end case;
            end if;
            f := f + 1;
         end loop;

         -- remontee de CS#
         t_haut := now; vu_haut := true;
         if now - t_bas > T_CSM then
            ERREUR( "CS# bas " & time'image( now - t_bas ) & " > tCSM" );
         end if;
         DQ_io   <= transport ( others => 'Z' ) after T_AR_i;
         RWDS_io <= transport 'Z' after T_AR_i;
         if genre = ECRITURE then
            if ( f - deb ) mod 2 /= 0 then ERREUR( "ecriture d'un nombre impair d'octets" ); end if;
            ne := ne + 1; ECRITURES_o <= ne;
         elsif genre = REG_ECRITURE then
            if f < deb + 2 or ( ISSI and f /= deb + 2 ) then
               ERREUR( "ecriture de registre incomplete" );
            elsif ISSI then
               if ab( 23 downto 16 ) = x"04" then cr := reg_n;
               else ERREUR( "ecriture d'un registre en lecture seule" ); end if;
            else
               case adr mod 256 is
                  when 0      => mr0 := reg_n( 15 downto 8 );
                  when 4      => mr4 := reg_n( 15 downto 8 );
                  when others => null;
               end case;
            end if;
         end if;
      end loop;
   end process;

end architecture MODELE;
