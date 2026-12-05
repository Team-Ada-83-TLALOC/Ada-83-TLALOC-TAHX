library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
------------------------------------------------------------------------------------------------------------------------
-- SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
-- SPDX-License-Identifier: GPL-3.0-or-later
------------------------------------------------------------------------------------------------------------------------
-- Ecrit par pnr_InO/puce/plots.py --bsr (brochage : COTES, chaine : ORDRE_BSR) ;
-- ne pas modifier a la main.
--
use work.TAHX_1_ISA.all;
use work.SOC_TYPES.all;
use work.SOC_BSR_TABLE.all;

        --------------------------------------------------------------------------------
        -- TAHX_SOC : sommet du SoC = TAHX_SOC_NOYAU (S13_TAHX_SOC.vhd) entoure du
        --   registre de balayage des plots SOC_BSR (S14_SOC_BSR.vhd), entre les
        --   triplets (sortie, validation, entree) du noyau et les ports, qui vont aux
        --   plots (pnr_InO/puce/src/tahx_puce.v). Memes ports qu'avant le BSR.
        --   Les plots JTAG et I2C_RAPPEL_o (sans plot) ne passent pas par le BSR.
        --------------------------------------------------------------------------------

entity TAHX_SOC is
   generic (
         MR_IMPULSION_G : positive := 36;                           -- MEM_RESET# : 1 us a 36 MHz
         MR_REPRISE_G   : positive := 3600;                         -- reprise des memoires : 100 us
         UART_DIV_G     : natural  := 311                           -- 115 200 bauds a 36 MHz
      );
   port (
      CLK_i          : in  std_logic;
      RESET_i        : in  std_logic;
      XA_SCLK_o      : out std_logic;
      XA_SCLK_OE_o   : out std_logic;
      XA_CS_N_o      : out std_logic_vector( 1 downto 0 );
      XA_CS_OE_o     : out std_logic;
      XA_DQ_o        : out std_logic_vector( 7 downto 0 );
      XA_DQ_OE_o     : out std_logic_vector( 7 downto 0 );
      XA_DQ_i        : in  std_logic_vector( 7 downto 0 );
      XA_DQS_o       : out std_logic;
      XA_DQS_OE_o    : out std_logic;
      XA_DQS_i       : in  std_logic := '0';
      XB_SCLK_o      : out std_logic;
      XB_SCLK_OE_o   : out std_logic;
      XB_CS_N_o      : out std_logic_vector( 1 downto 0 );
      XB_CS_OE_o     : out std_logic;
      XB_DQ_o        : out std_logic_vector( 7 downto 0 );
      XB_DQ_OE_o     : out std_logic_vector( 7 downto 0 );
      XB_DQ_i        : in  std_logic_vector( 7 downto 0 );
      XB_DQS_o       : out std_logic;
      XB_DQS_OE_o    : out std_logic;
      XB_DQS_i       : in  std_logic := '0';
      MEM_RESET_A_N_o: out std_logic;
      MEM_RESET_B_N_o: out std_logic;
      MEM_RESET_OE_o : out std_logic;
      UART_TX_o      : out std_logic;
      UART_RX_i      : in  std_logic;
      SCL_o          : out std_logic;
      SCL_OE_o       : out std_logic;
      SCL_i          : in  std_logic;
      SDA_o          : out std_logic;
      SDA_OE_o       : out std_logic;
      SDA_i          : in  std_logic;
      I2C_RAPPEL_o   : out std_logic;
      GPIO_o         : out std_logic_vector( 7 downto 0 );
      GPIO_OE_o      : out std_logic_vector( 7 downto 0 );
      GPIO_i         : in  std_logic_vector( 7 downto 0 );
      TCK_i          : in  std_logic;
      TMS_i          : in  std_logic;
      TDI_i          : in  std_logic;
      TDO_o          : out std_logic;
      TDO_OE_o       : out std_logic
   );
end entity TAHX_SOC;

architecture STRUCTURE of TAHX_SOC is

   signal n_CLK_i          : std_logic;
   signal n_GPIO_OE_o      : std_logic_vector( 7 downto 0 );
   signal n_GPIO_i         : std_logic_vector( 7 downto 0 );
   signal n_GPIO_o         : std_logic_vector( 7 downto 0 );
   signal n_MEM_RESET_A_N_o: std_logic;
   signal n_MEM_RESET_B_N_o: std_logic;
   signal n_MEM_RESET_OE_o : std_logic;
   signal n_RESET_i        : std_logic;
   signal n_SCL_OE_o       : std_logic;
   signal n_SCL_i          : std_logic;
   signal n_SCL_o          : std_logic;
   signal n_SDA_OE_o       : std_logic;
   signal n_SDA_i          : std_logic;
   signal n_SDA_o          : std_logic;
   signal n_UART_RX_i      : std_logic;
   signal n_UART_TX_o      : std_logic;
   signal n_XA_CS_N_o      : std_logic_vector( 1 downto 0 );
   signal n_XA_CS_OE_o     : std_logic;
   signal n_XA_DQS_OE_o    : std_logic;
   signal n_XA_DQS_i       : std_logic;
   signal n_XA_DQS_o       : std_logic;
   signal n_XA_DQ_OE_o     : std_logic_vector( 7 downto 0 );
   signal n_XA_DQ_i        : std_logic_vector( 7 downto 0 );
   signal n_XA_DQ_o        : std_logic_vector( 7 downto 0 );
   signal n_XA_SCLK_OE_o   : std_logic;
   signal n_XA_SCLK_o      : std_logic;
   signal n_XB_CS_N_o      : std_logic_vector( 1 downto 0 );
   signal n_XB_CS_OE_o     : std_logic;
   signal n_XB_DQS_OE_o    : std_logic;
   signal n_XB_DQS_i       : std_logic;
   signal n_XB_DQS_o       : std_logic;
   signal n_XB_DQ_OE_o     : std_logic_vector( 7 downto 0 );
   signal n_XB_DQ_i        : std_logic_vector( 7 downto 0 );
   signal n_XB_DQ_o        : std_logic_vector( 7 downto 0 );
   signal n_XB_SCLK_OE_o   : std_logic;
   signal n_XB_SCLK_o      : std_logic;
   signal c_o, c_oe, c_i, p_o, p_oe, p_i : std_logic_vector( 0 to BSR_NB_PLOTS - 1 );
   signal bsr_extest, bsr_capture, bsr_shift, bsr_update, bsr_tdo : std_logic;

begin

   U_NOYAU : entity work.TAHX_SOC_NOYAU
      generic map ( MR_IMPULSION_G => MR_IMPULSION_G, MR_REPRISE_G => MR_REPRISE_G, UART_DIV_G => UART_DIV_G )
      port map (
         CLK_i => n_CLK_i,
         RESET_i => n_RESET_i,
         XA_SCLK_o => n_XA_SCLK_o,
         XA_SCLK_OE_o => n_XA_SCLK_OE_o,
         XA_CS_N_o => n_XA_CS_N_o,
         XA_CS_OE_o => n_XA_CS_OE_o,
         XA_DQ_o => n_XA_DQ_o,
         XA_DQ_OE_o => n_XA_DQ_OE_o,
         XA_DQ_i => n_XA_DQ_i,
         XA_DQS_o => n_XA_DQS_o,
         XA_DQS_OE_o => n_XA_DQS_OE_o,
         XA_DQS_i => n_XA_DQS_i,
         XB_SCLK_o => n_XB_SCLK_o,
         XB_SCLK_OE_o => n_XB_SCLK_OE_o,
         XB_CS_N_o => n_XB_CS_N_o,
         XB_CS_OE_o => n_XB_CS_OE_o,
         XB_DQ_o => n_XB_DQ_o,
         XB_DQ_OE_o => n_XB_DQ_OE_o,
         XB_DQ_i => n_XB_DQ_i,
         XB_DQS_o => n_XB_DQS_o,
         XB_DQS_OE_o => n_XB_DQS_OE_o,
         XB_DQS_i => n_XB_DQS_i,
         MEM_RESET_A_N_o => n_MEM_RESET_A_N_o,
         MEM_RESET_B_N_o => n_MEM_RESET_B_N_o,
         MEM_RESET_OE_o => n_MEM_RESET_OE_o,
         UART_TX_o => n_UART_TX_o,
         UART_RX_i => n_UART_RX_i,
         SCL_o => n_SCL_o,
         SCL_OE_o => n_SCL_OE_o,
         SCL_i => n_SCL_i,
         SDA_o => n_SDA_o,
         SDA_OE_o => n_SDA_OE_o,
         SDA_i => n_SDA_i,
         I2C_RAPPEL_o => I2C_RAPPEL_o,
         GPIO_o => n_GPIO_o,
         GPIO_OE_o => n_GPIO_OE_o,
         GPIO_i => n_GPIO_i,
         TCK_i => TCK_i,
         TMS_i => TMS_i,
         TDI_i => TDI_i,
         TDO_o => TDO_o,
         TDO_OE_o => TDO_OE_o,
         BSR_EXTEST_o => bsr_extest,
         BSR_CAPTURE_o => bsr_capture,
         BSR_SHIFT_o => bsr_shift,
         BSR_UPDATE_o => bsr_update,
         BSR_TDO_i => bsr_tdo
      );

   U_BSR : entity work.SOC_BSR
      port map (
         TCK_i => TCK_i, RESET_i => RESET_i, TDI_i => TDI_i, TDO_o => bsr_tdo,
         EXTEST_i => bsr_extest, CAPTURE_i => bsr_capture, SHIFT_i => bsr_shift,
         UPDATE_i => bsr_update,
         C_O_i => c_o, C_OE_i => c_oe, C_I_o => c_i, P_O_o => p_o, P_OE_o => p_oe,
         P_I_i => p_i );

   -- correspondance plots <-> ports
   -- GPIO3 (bidir)
   c_o( P_GPIO3 ) <= n_GPIO_o(3);
   GPIO_o(3) <= p_o( P_GPIO3 );
   c_oe( P_GPIO3 ) <= n_GPIO_OE_o(3);
   GPIO_OE_o(3) <= p_oe( P_GPIO3 );
   p_i( P_GPIO3 ) <= GPIO_i(3);
   n_GPIO_i(3) <= c_i( P_GPIO3 );
   -- GPIO2 (bidir)
   c_o( P_GPIO2 ) <= n_GPIO_o(2);
   GPIO_o(2) <= p_o( P_GPIO2 );
   c_oe( P_GPIO2 ) <= n_GPIO_OE_o(2);
   GPIO_OE_o(2) <= p_oe( P_GPIO2 );
   p_i( P_GPIO2 ) <= GPIO_i(2);
   n_GPIO_i(2) <= c_i( P_GPIO2 );
   -- RESET (in)
   c_o( P_RESET ) <= '0';
   c_oe( P_RESET ) <= '0';
   p_i( P_RESET ) <= RESET_i;
   n_RESET_i <= c_i( P_RESET );
   -- CLK (in)
   c_o( P_CLK ) <= '0';
   c_oe( P_CLK ) <= '0';
   p_i( P_CLK ) <= CLK_i;
   n_CLK_i <= c_i( P_CLK );
   -- GPIO1 (bidir)
   c_o( P_GPIO1 ) <= n_GPIO_o(1);
   GPIO_o(1) <= p_o( P_GPIO1 );
   c_oe( P_GPIO1 ) <= n_GPIO_OE_o(1);
   GPIO_OE_o(1) <= p_oe( P_GPIO1 );
   p_i( P_GPIO1 ) <= GPIO_i(1);
   n_GPIO_i(1) <= c_i( P_GPIO1 );
   -- GPIO0 (bidir)
   c_o( P_GPIO0 ) <= n_GPIO_o(0);
   GPIO_o(0) <= p_o( P_GPIO0 );
   c_oe( P_GPIO0 ) <= n_GPIO_OE_o(0);
   GPIO_OE_o(0) <= p_oe( P_GPIO0 );
   p_i( P_GPIO0 ) <= GPIO_i(0);
   n_GPIO_i(0) <= c_i( P_GPIO0 );
   -- XA_DQ7 (bidir)
   c_o( P_XA_DQ7 ) <= n_XA_DQ_o(7);
   XA_DQ_o(7) <= p_o( P_XA_DQ7 );
   c_oe( P_XA_DQ7 ) <= n_XA_DQ_OE_o(7);
   XA_DQ_OE_o(7) <= p_oe( P_XA_DQ7 );
   p_i( P_XA_DQ7 ) <= XA_DQ_i(7);
   n_XA_DQ_i(7) <= c_i( P_XA_DQ7 );
   -- XA_DQ6 (bidir)
   c_o( P_XA_DQ6 ) <= n_XA_DQ_o(6);
   XA_DQ_o(6) <= p_o( P_XA_DQ6 );
   c_oe( P_XA_DQ6 ) <= n_XA_DQ_OE_o(6);
   XA_DQ_OE_o(6) <= p_oe( P_XA_DQ6 );
   p_i( P_XA_DQ6 ) <= XA_DQ_i(6);
   n_XA_DQ_i(6) <= c_i( P_XA_DQ6 );
   -- XA_DQ5 (bidir)
   c_o( P_XA_DQ5 ) <= n_XA_DQ_o(5);
   XA_DQ_o(5) <= p_o( P_XA_DQ5 );
   c_oe( P_XA_DQ5 ) <= n_XA_DQ_OE_o(5);
   XA_DQ_OE_o(5) <= p_oe( P_XA_DQ5 );
   p_i( P_XA_DQ5 ) <= XA_DQ_i(5);
   n_XA_DQ_i(5) <= c_i( P_XA_DQ5 );
   -- XA_DQ4 (bidir)
   c_o( P_XA_DQ4 ) <= n_XA_DQ_o(4);
   XA_DQ_o(4) <= p_o( P_XA_DQ4 );
   c_oe( P_XA_DQ4 ) <= n_XA_DQ_OE_o(4);
   XA_DQ_OE_o(4) <= p_oe( P_XA_DQ4 );
   p_i( P_XA_DQ4 ) <= XA_DQ_i(4);
   n_XA_DQ_i(4) <= c_i( P_XA_DQ4 );
   -- XA_DQS (bidir)
   c_o( P_XA_DQS ) <= n_XA_DQS_o;
   XA_DQS_o <= p_o( P_XA_DQS );
   c_oe( P_XA_DQS ) <= n_XA_DQS_OE_o;
   XA_DQS_OE_o <= p_oe( P_XA_DQS );
   p_i( P_XA_DQS ) <= XA_DQS_i;
   n_XA_DQS_i <= c_i( P_XA_DQS );
   -- XA_SCLK (tri)
   c_o( P_XA_SCLK ) <= n_XA_SCLK_o;
   XA_SCLK_o <= p_o( P_XA_SCLK );
   c_oe( P_XA_SCLK ) <= n_XA_SCLK_OE_o;
   XA_SCLK_OE_o <= p_oe( P_XA_SCLK );
   p_i( P_XA_SCLK ) <= '0';
   -- XA_DQ3 (bidir)
   c_o( P_XA_DQ3 ) <= n_XA_DQ_o(3);
   XA_DQ_o(3) <= p_o( P_XA_DQ3 );
   c_oe( P_XA_DQ3 ) <= n_XA_DQ_OE_o(3);
   XA_DQ_OE_o(3) <= p_oe( P_XA_DQ3 );
   p_i( P_XA_DQ3 ) <= XA_DQ_i(3);
   n_XA_DQ_i(3) <= c_i( P_XA_DQ3 );
   -- XA_DQ2 (bidir)
   c_o( P_XA_DQ2 ) <= n_XA_DQ_o(2);
   XA_DQ_o(2) <= p_o( P_XA_DQ2 );
   c_oe( P_XA_DQ2 ) <= n_XA_DQ_OE_o(2);
   XA_DQ_OE_o(2) <= p_oe( P_XA_DQ2 );
   p_i( P_XA_DQ2 ) <= XA_DQ_i(2);
   n_XA_DQ_i(2) <= c_i( P_XA_DQ2 );
   -- XA_DQ1 (bidir)
   c_o( P_XA_DQ1 ) <= n_XA_DQ_o(1);
   XA_DQ_o(1) <= p_o( P_XA_DQ1 );
   c_oe( P_XA_DQ1 ) <= n_XA_DQ_OE_o(1);
   XA_DQ_OE_o(1) <= p_oe( P_XA_DQ1 );
   p_i( P_XA_DQ1 ) <= XA_DQ_i(1);
   n_XA_DQ_i(1) <= c_i( P_XA_DQ1 );
   -- XA_DQ0 (bidir)
   c_o( P_XA_DQ0 ) <= n_XA_DQ_o(0);
   XA_DQ_o(0) <= p_o( P_XA_DQ0 );
   c_oe( P_XA_DQ0 ) <= n_XA_DQ_OE_o(0);
   XA_DQ_OE_o(0) <= p_oe( P_XA_DQ0 );
   p_i( P_XA_DQ0 ) <= XA_DQ_i(0);
   n_XA_DQ_i(0) <= c_i( P_XA_DQ0 );
   -- XA_CS0_N (tri)
   c_o( P_XA_CS0_N ) <= n_XA_CS_N_o(0);
   XA_CS_N_o(0) <= p_o( P_XA_CS0_N );
   c_oe( P_XA_CS0_N ) <= n_XA_CS_OE_o;
   XA_CS_OE_o <= p_oe( P_XA_CS0_N );
   p_i( P_XA_CS0_N ) <= '0';
   -- XA_CS1_N (tri)
   c_o( P_XA_CS1_N ) <= n_XA_CS_N_o(1);
   XA_CS_N_o(1) <= p_o( P_XA_CS1_N );
   c_oe( P_XA_CS1_N ) <= n_XA_CS_OE_o;
   p_i( P_XA_CS1_N ) <= '0';
   -- MEM_RESET_A_N (tri)
   c_o( P_MEM_RESET_A_N ) <= n_MEM_RESET_A_N_o;
   MEM_RESET_A_N_o <= p_o( P_MEM_RESET_A_N );
   c_oe( P_MEM_RESET_A_N ) <= n_MEM_RESET_OE_o;
   MEM_RESET_OE_o <= p_oe( P_MEM_RESET_A_N );
   p_i( P_MEM_RESET_A_N ) <= '0';
   -- XB_DQ7 (bidir)
   c_o( P_XB_DQ7 ) <= n_XB_DQ_o(7);
   XB_DQ_o(7) <= p_o( P_XB_DQ7 );
   c_oe( P_XB_DQ7 ) <= n_XB_DQ_OE_o(7);
   XB_DQ_OE_o(7) <= p_oe( P_XB_DQ7 );
   p_i( P_XB_DQ7 ) <= XB_DQ_i(7);
   n_XB_DQ_i(7) <= c_i( P_XB_DQ7 );
   -- XB_DQ6 (bidir)
   c_o( P_XB_DQ6 ) <= n_XB_DQ_o(6);
   XB_DQ_o(6) <= p_o( P_XB_DQ6 );
   c_oe( P_XB_DQ6 ) <= n_XB_DQ_OE_o(6);
   XB_DQ_OE_o(6) <= p_oe( P_XB_DQ6 );
   p_i( P_XB_DQ6 ) <= XB_DQ_i(6);
   n_XB_DQ_i(6) <= c_i( P_XB_DQ6 );
   -- XB_DQ5 (bidir)
   c_o( P_XB_DQ5 ) <= n_XB_DQ_o(5);
   XB_DQ_o(5) <= p_o( P_XB_DQ5 );
   c_oe( P_XB_DQ5 ) <= n_XB_DQ_OE_o(5);
   XB_DQ_OE_o(5) <= p_oe( P_XB_DQ5 );
   p_i( P_XB_DQ5 ) <= XB_DQ_i(5);
   n_XB_DQ_i(5) <= c_i( P_XB_DQ5 );
   -- XB_DQ4 (bidir)
   c_o( P_XB_DQ4 ) <= n_XB_DQ_o(4);
   XB_DQ_o(4) <= p_o( P_XB_DQ4 );
   c_oe( P_XB_DQ4 ) <= n_XB_DQ_OE_o(4);
   XB_DQ_OE_o(4) <= p_oe( P_XB_DQ4 );
   p_i( P_XB_DQ4 ) <= XB_DQ_i(4);
   n_XB_DQ_i(4) <= c_i( P_XB_DQ4 );
   -- XB_DQS (bidir)
   c_o( P_XB_DQS ) <= n_XB_DQS_o;
   XB_DQS_o <= p_o( P_XB_DQS );
   c_oe( P_XB_DQS ) <= n_XB_DQS_OE_o;
   XB_DQS_OE_o <= p_oe( P_XB_DQS );
   p_i( P_XB_DQS ) <= XB_DQS_i;
   n_XB_DQS_i <= c_i( P_XB_DQS );
   -- XB_SCLK (tri)
   c_o( P_XB_SCLK ) <= n_XB_SCLK_o;
   XB_SCLK_o <= p_o( P_XB_SCLK );
   c_oe( P_XB_SCLK ) <= n_XB_SCLK_OE_o;
   XB_SCLK_OE_o <= p_oe( P_XB_SCLK );
   p_i( P_XB_SCLK ) <= '0';
   -- XB_DQ3 (bidir)
   c_o( P_XB_DQ3 ) <= n_XB_DQ_o(3);
   XB_DQ_o(3) <= p_o( P_XB_DQ3 );
   c_oe( P_XB_DQ3 ) <= n_XB_DQ_OE_o(3);
   XB_DQ_OE_o(3) <= p_oe( P_XB_DQ3 );
   p_i( P_XB_DQ3 ) <= XB_DQ_i(3);
   n_XB_DQ_i(3) <= c_i( P_XB_DQ3 );
   -- XB_DQ2 (bidir)
   c_o( P_XB_DQ2 ) <= n_XB_DQ_o(2);
   XB_DQ_o(2) <= p_o( P_XB_DQ2 );
   c_oe( P_XB_DQ2 ) <= n_XB_DQ_OE_o(2);
   XB_DQ_OE_o(2) <= p_oe( P_XB_DQ2 );
   p_i( P_XB_DQ2 ) <= XB_DQ_i(2);
   n_XB_DQ_i(2) <= c_i( P_XB_DQ2 );
   -- XB_DQ1 (bidir)
   c_o( P_XB_DQ1 ) <= n_XB_DQ_o(1);
   XB_DQ_o(1) <= p_o( P_XB_DQ1 );
   c_oe( P_XB_DQ1 ) <= n_XB_DQ_OE_o(1);
   XB_DQ_OE_o(1) <= p_oe( P_XB_DQ1 );
   p_i( P_XB_DQ1 ) <= XB_DQ_i(1);
   n_XB_DQ_i(1) <= c_i( P_XB_DQ1 );
   -- XB_DQ0 (bidir)
   c_o( P_XB_DQ0 ) <= n_XB_DQ_o(0);
   XB_DQ_o(0) <= p_o( P_XB_DQ0 );
   c_oe( P_XB_DQ0 ) <= n_XB_DQ_OE_o(0);
   XB_DQ_OE_o(0) <= p_oe( P_XB_DQ0 );
   p_i( P_XB_DQ0 ) <= XB_DQ_i(0);
   n_XB_DQ_i(0) <= c_i( P_XB_DQ0 );
   -- XB_CS0_N (tri)
   c_o( P_XB_CS0_N ) <= n_XB_CS_N_o(0);
   XB_CS_N_o(0) <= p_o( P_XB_CS0_N );
   c_oe( P_XB_CS0_N ) <= n_XB_CS_OE_o;
   XB_CS_OE_o <= p_oe( P_XB_CS0_N );
   p_i( P_XB_CS0_N ) <= '0';
   -- XB_CS1_N (tri)
   c_o( P_XB_CS1_N ) <= n_XB_CS_N_o(1);
   XB_CS_N_o(1) <= p_o( P_XB_CS1_N );
   c_oe( P_XB_CS1_N ) <= n_XB_CS_OE_o;
   p_i( P_XB_CS1_N ) <= '0';
   -- MEM_RESET_B_N (tri)
   c_o( P_MEM_RESET_B_N ) <= n_MEM_RESET_B_N_o;
   MEM_RESET_B_N_o <= p_o( P_MEM_RESET_B_N );
   c_oe( P_MEM_RESET_B_N ) <= n_MEM_RESET_OE_o;
   p_i( P_MEM_RESET_B_N ) <= '0';
   -- UART_TX (out)
   c_o( P_UART_TX ) <= n_UART_TX_o;
   UART_TX_o <= p_o( P_UART_TX );
   c_oe( P_UART_TX ) <= '1';
   p_i( P_UART_TX ) <= '0';
   -- UART_RX (in)
   c_o( P_UART_RX ) <= '0';
   c_oe( P_UART_RX ) <= '0';
   p_i( P_UART_RX ) <= UART_RX_i;
   n_UART_RX_i <= c_i( P_UART_RX );
   -- SCL (bidir)
   c_o( P_SCL ) <= n_SCL_o;
   SCL_o <= p_o( P_SCL );
   c_oe( P_SCL ) <= n_SCL_OE_o;
   SCL_OE_o <= p_oe( P_SCL );
   p_i( P_SCL ) <= SCL_i;
   n_SCL_i <= c_i( P_SCL );
   -- SDA (bidir)
   c_o( P_SDA ) <= n_SDA_o;
   SDA_o <= p_o( P_SDA );
   c_oe( P_SDA ) <= n_SDA_OE_o;
   SDA_OE_o <= p_oe( P_SDA );
   p_i( P_SDA ) <= SDA_i;
   n_SDA_i <= c_i( P_SDA );
   -- GPIO4 (bidir)
   c_o( P_GPIO4 ) <= n_GPIO_o(4);
   GPIO_o(4) <= p_o( P_GPIO4 );
   c_oe( P_GPIO4 ) <= n_GPIO_OE_o(4);
   GPIO_OE_o(4) <= p_oe( P_GPIO4 );
   p_i( P_GPIO4 ) <= GPIO_i(4);
   n_GPIO_i(4) <= c_i( P_GPIO4 );
   -- GPIO5 (bidir)
   c_o( P_GPIO5 ) <= n_GPIO_o(5);
   GPIO_o(5) <= p_o( P_GPIO5 );
   c_oe( P_GPIO5 ) <= n_GPIO_OE_o(5);
   GPIO_OE_o(5) <= p_oe( P_GPIO5 );
   p_i( P_GPIO5 ) <= GPIO_i(5);
   n_GPIO_i(5) <= c_i( P_GPIO5 );
   -- GPIO6 (bidir)
   c_o( P_GPIO6 ) <= n_GPIO_o(6);
   GPIO_o(6) <= p_o( P_GPIO6 );
   c_oe( P_GPIO6 ) <= n_GPIO_OE_o(6);
   GPIO_OE_o(6) <= p_oe( P_GPIO6 );
   p_i( P_GPIO6 ) <= GPIO_i(6);
   n_GPIO_i(6) <= c_i( P_GPIO6 );
   -- GPIO7 (bidir)
   c_o( P_GPIO7 ) <= n_GPIO_o(7);
   GPIO_o(7) <= p_o( P_GPIO7 );
   c_oe( P_GPIO7 ) <= n_GPIO_OE_o(7);
   GPIO_OE_o(7) <= p_oe( P_GPIO7 );
   p_i( P_GPIO7 ) <= GPIO_i(7);
   n_GPIO_i(7) <= c_i( P_GPIO7 );

end architecture STRUCTURE;
