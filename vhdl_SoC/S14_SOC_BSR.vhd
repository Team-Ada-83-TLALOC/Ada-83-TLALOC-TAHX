library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
------------------------------------------------------------------------------------------------------------------------
-- SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
-- SPDX-License-Identifier: GPL-3.0-or-later
------------------------------------------------------------------------------------------------------------------------
--
use work.SOC_BSR_TABLE.all;

        --------------------------------------------------------------------------------
        -- SOC_BSR : registre de balayage des plots (boundary scan, IEEE 1149.1), domaine
        --   TCK (ARCHI_SOC_TAHX.md § 5.1, NOTE_AVANT_FABRICATION_TAHX.md § 3 ; 4 decembre).
        --
        -- Entre les triplets (sortie, validation, entree) de TAHX_SOC_NOYAU et les plots,
        -- un plot de signal par indice p (0 .. BSR_NB_PLOTS - 1). La table des cellules
        -- (SOC_BSR_TABLE, ecrite par pnr_InO/puce/plots.py --bsr) donne pour chacune son
        -- genre et son plot ; la cellule 0 est la plus proche de TDO (numerotation BSDL) :
        --   CEL_ENTREE   capture l'entree du plot (BC_4 : input, clock) ;
        --   CEL_SORTIE   capture la sortie du coeur ; en EXTEST, pilote le plot (BC_1) ;
        --   CEL_CONTROLE capture la validation du coeur ; en EXTEST, valide le plot (BC_1,
        --                1 = pilote, valeur sure 0) ; une cellule peut valider plusieurs
        --                plots (validation partagee dans le RTL : CS# d'un port, MEM_RESET#).
        -- Commandes du TAP (JTAG_TAP, niveaux pendant l'etat, pris au front montant de TCK) :
        -- CAPTURE (Capture-DR), SHIFT (Shift-DR : TDI -> cellule BSR_LONGUEUR - 1 -> ...
        -- -> cellule 0 -> TDO), UPDATE (Update-DR : registres de mise a jour) ; EXTEST.
        -- RESET_i (RESET de la puce, asynchrone, comme le TAP) remet les registres a 0 :
        -- plots non valides si EXTEST suit sans PRELOAD.
        -- Hors EXTEST, le plot recoit la sortie et la validation du coeur (un
        -- multiplexeur par sortie et par validation) ; les entrees passent sans
        -- multiplexeur (pas d'INTEST).
        --------------------------------------------------------------------------------

entity SOC_BSR is
   port (
      TCK_i      : in  std_logic;
      RESET_i    : in  std_logic;
      TDI_i      : in  std_logic;
      TDO_o      : out std_logic;                                -- vers BSR_TDO_i du TAP
      EXTEST_i   : in  std_logic;
      CAPTURE_i  : in  std_logic;
      SHIFT_i    : in  std_logic;
      UPDATE_i   : in  std_logic;

      C_O_i      : in  std_logic_vector( 0 to BSR_NB_PLOTS - 1 );   -- sorties du coeur
      C_OE_i     : in  std_logic_vector( 0 to BSR_NB_PLOTS - 1 );   -- validations du coeur
      C_I_o      : out std_logic_vector( 0 to BSR_NB_PLOTS - 1 );   -- entrees vers le coeur
      P_O_o      : out std_logic_vector( 0 to BSR_NB_PLOTS - 1 );   -- vers les plots
      P_OE_o     : out std_logic_vector( 0 to BSR_NB_PLOTS - 1 );
      P_I_i      : in  std_logic_vector( 0 to BSR_NB_PLOTS - 1 )    -- depuis les plots
   );
end entity SOC_BSR;

architecture RTL of SOC_BSR is

   signal sr : std_logic_vector( 0 to BSR_LONGUEUR - 1 );        -- capture et decalage
   signal ud : std_logic_vector( 0 to BSR_LONGUEUR - 1 );        -- mise a jour

begin

   TDO_o <= sr( 0 );
   C_I_o <= P_I_i;

   CHAINE : process( TCK_i, RESET_i )
   begin
      if RESET_i = '1' then
         sr <= ( others => '0' );
         ud <= ( others => '0' );
      elsif rising_edge( TCK_i ) then
         if CAPTURE_i = '1' then
            for i in 0 to BSR_LONGUEUR - 1 loop
               case BSR_GENRE( i ) is
                  when CEL_ENTREE   => sr( i ) <= P_I_i( BSR_PLOT( i ) );
                  when CEL_SORTIE   => sr( i ) <= C_O_i( BSR_PLOT( i ) );
                  when CEL_CONTROLE => sr( i ) <= C_OE_i( BSR_PLOT( i ) );
               end case;
            end loop;
         elsif SHIFT_i = '1' then
            sr( BSR_LONGUEUR - 1 ) <= TDI_i;
            for i in 0 to BSR_LONGUEUR - 2 loop
               sr( i ) <= sr( i + 1 );
            end loop;
         end if;
         if UPDATE_i = '1' then
            for i in 0 to BSR_LONGUEUR - 1 loop
               if BSR_GENRE( i ) /= CEL_ENTREE then
                  ud( i ) <= sr( i );
               end if;
            end loop;
         end if;
      end if;
   end process;

   PLOTS : for p in 0 to BSR_NB_PLOTS - 1 generate
      SORTIE : if PLOT_SORTIE( p ) >= 0 generate
         P_O_o( p ) <= ud( PLOT_SORTIE( p ) ) when EXTEST_i = '1' else C_O_i( p );
      end generate;
      SANS_SORTIE : if PLOT_SORTIE( p ) < 0 generate
         P_O_o( p ) <= C_O_i( p );
      end generate;
      VALIDATION : if PLOT_CONTROLE( p ) >= 0 generate
         P_OE_o( p ) <= ud( PLOT_CONTROLE( p ) ) when EXTEST_i = '1' else C_OE_i( p );
      end generate;
      SANS_VALIDATION : if PLOT_CONTROLE( p ) < 0 generate
         P_OE_o( p ) <= C_OE_i( p );
      end generate;
   end generate;

end architecture RTL;
