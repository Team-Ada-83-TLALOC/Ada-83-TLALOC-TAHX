// Puce TAHX : plots sg13cmos5l_io autour de TAHX_SOC.
// Ecrit par pnr_InO/puce/plots.py (brochage : COTES) ; ne pas modifier a la main.
`default_nettype none

module tahx_puce (
`ifdef USE_POWER_PINS
   inout wire VDD,
   inout wire VSS,
   inout wire IOVDD,
   inout wire IOVSS,
`endif
   inout wire MEM_RESET_A_N,
   inout wire XA_CS1_N,
   inout wire XA_CS0_N,
   inout wire XA_DQ0,
   inout wire XA_DQ1,
   inout wire XA_DQ2,
   inout wire XA_DQ3,
   inout wire XA_SCLK,
   inout wire XA_DQS,
   inout wire XA_DQ4,
   inout wire XA_DQ5,
   inout wire XA_DQ6,
   inout wire XA_DQ7,
   inout wire XB_DQ7,
   inout wire XB_DQ6,
   inout wire XB_DQ5,
   inout wire XB_DQ4,
   inout wire XB_DQS,
   inout wire XB_SCLK,
   inout wire XB_DQ3,
   inout wire XB_DQ2,
   inout wire XB_DQ1,
   inout wire XB_DQ0,
   inout wire XB_CS0_N,
   inout wire XB_CS1_N,
   inout wire MEM_RESET_B_N,
   inout wire UART_TX,
   inout wire UART_RX,
   inout wire SCL,
   inout wire SDA,
   inout wire GPIO4,
   inout wire GPIO5,
   inout wire GPIO6,
   inout wire GPIO7,
   inout wire TCK,
   inout wire TMS,
   inout wire TDI,
   inout wire TDO,
   inout wire GPIO0,
   inout wire GPIO1,
   inout wire CLK,
   inout wire RESET,
   inout wire GPIO2,
   inout wire GPIO3
);

   wire s_clk_i;
   wire s_gpio_i_0;
   wire s_gpio_i_1;
   wire s_gpio_i_2;
   wire s_gpio_i_3;
   wire s_gpio_i_4;
   wire s_gpio_i_5;
   wire s_gpio_i_6;
   wire s_gpio_i_7;
   wire s_gpio_o_0;
   wire s_gpio_o_1;
   wire s_gpio_o_2;
   wire s_gpio_o_3;
   wire s_gpio_o_4;
   wire s_gpio_o_5;
   wire s_gpio_o_6;
   wire s_gpio_o_7;
   wire s_gpio_oe_o_0;
   wire s_gpio_oe_o_1;
   wire s_gpio_oe_o_2;
   wire s_gpio_oe_o_3;
   wire s_gpio_oe_o_4;
   wire s_gpio_oe_o_5;
   wire s_gpio_oe_o_6;
   wire s_gpio_oe_o_7;
   wire s_mem_reset_a_n_o;
   wire s_mem_reset_b_n_o;
   wire s_mem_reset_oe_o;
   wire s_reset_i;
   wire s_scl_i;
   wire s_scl_o;
   wire s_scl_oe_o;
   wire s_sda_i;
   wire s_sda_o;
   wire s_sda_oe_o;
   wire s_tck_i;
   wire s_tdi_i;
   wire s_tdo_o;
   wire s_tdo_oe_o;
   wire s_tms_i;
   wire s_uart_rx_i;
   wire s_uart_tx_o;
   wire s_xa_cs_n_o_0;
   wire s_xa_cs_n_o_1;
   wire s_xa_cs_oe_o;
   wire s_xa_dq_i_0;
   wire s_xa_dq_i_1;
   wire s_xa_dq_i_2;
   wire s_xa_dq_i_3;
   wire s_xa_dq_i_4;
   wire s_xa_dq_i_5;
   wire s_xa_dq_i_6;
   wire s_xa_dq_i_7;
   wire s_xa_dq_o_0;
   wire s_xa_dq_o_1;
   wire s_xa_dq_o_2;
   wire s_xa_dq_o_3;
   wire s_xa_dq_o_4;
   wire s_xa_dq_o_5;
   wire s_xa_dq_o_6;
   wire s_xa_dq_o_7;
   wire s_xa_dq_oe_o_0;
   wire s_xa_dq_oe_o_1;
   wire s_xa_dq_oe_o_2;
   wire s_xa_dq_oe_o_3;
   wire s_xa_dq_oe_o_4;
   wire s_xa_dq_oe_o_5;
   wire s_xa_dq_oe_o_6;
   wire s_xa_dq_oe_o_7;
   wire s_xa_dqs_i;
   wire s_xa_dqs_o;
   wire s_xa_dqs_oe_o;
   wire s_xa_sclk_o;
   wire s_xa_sclk_oe_o;
   wire s_xb_cs_n_o_0;
   wire s_xb_cs_n_o_1;
   wire s_xb_cs_oe_o;
   wire s_xb_dq_i_0;
   wire s_xb_dq_i_1;
   wire s_xb_dq_i_2;
   wire s_xb_dq_i_3;
   wire s_xb_dq_i_4;
   wire s_xb_dq_i_5;
   wire s_xb_dq_i_6;
   wire s_xb_dq_i_7;
   wire s_xb_dq_o_0;
   wire s_xb_dq_o_1;
   wire s_xb_dq_o_2;
   wire s_xb_dq_o_3;
   wire s_xb_dq_o_4;
   wire s_xb_dq_o_5;
   wire s_xb_dq_o_6;
   wire s_xb_dq_o_7;
   wire s_xb_dq_oe_o_0;
   wire s_xb_dq_oe_o_1;
   wire s_xb_dq_oe_o_2;
   wire s_xb_dq_oe_o_3;
   wire s_xb_dq_oe_o_4;
   wire s_xb_dq_oe_o_5;
   wire s_xb_dq_oe_o_6;
   wire s_xb_dq_oe_o_7;
   wire s_xb_dqs_i;
   wire s_xb_dqs_o;
   wire s_xb_dqs_oe_o;
   wire s_xb_sclk_o;
   wire s_xb_sclk_oe_o;

   sg13cmos5l_IOPadTriOut4mA p_mem_reset_a_n (  // WEST 0
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_mem_reset_a_n_o), .c2p_en(s_mem_reset_oe_o), .pad(MEM_RESET_A_N)
   );
   sg13cmos5l_IOPadTriOut16mA p_xa_cs1_n (  // WEST 1
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_cs_n_o_1), .c2p_en(s_xa_cs_oe_o), .pad(XA_CS1_N)
   );
   sg13cmos5l_IOPadTriOut16mA p_xa_cs0_n (  // WEST 2
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_cs_n_o_0), .c2p_en(s_xa_cs_oe_o), .pad(XA_CS0_N)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq0 (  // WEST 3
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_0), .c2p_en(s_xa_dq_oe_o_0), .p2c(s_xa_dq_i_0), .pad(XA_DQ0)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq1 (  // WEST 4
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_1), .c2p_en(s_xa_dq_oe_o_1), .p2c(s_xa_dq_i_1), .pad(XA_DQ1)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq2 (  // WEST 5
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_2), .c2p_en(s_xa_dq_oe_o_2), .p2c(s_xa_dq_i_2), .pad(XA_DQ2)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq3 (  // WEST 6
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_3), .c2p_en(s_xa_dq_oe_o_3), .p2c(s_xa_dq_i_3), .pad(XA_DQ3)
   );
   (* keep *)
   sg13cmos5l_IOPadIOVss p_iovss_1 (  // WEST 7
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadIOVdd p_iovdd_1 (  // WEST 8
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadTriOut16mA p_xa_sclk (  // WEST 9
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_sclk_o), .c2p_en(s_xa_sclk_oe_o), .pad(XA_SCLK)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dqs (  // WEST 10
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dqs_o), .c2p_en(s_xa_dqs_oe_o), .p2c(s_xa_dqs_i), .pad(XA_DQS)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq4 (  // WEST 11
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_4), .c2p_en(s_xa_dq_oe_o_4), .p2c(s_xa_dq_i_4), .pad(XA_DQ4)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq5 (  // WEST 12
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_5), .c2p_en(s_xa_dq_oe_o_5), .p2c(s_xa_dq_i_5), .pad(XA_DQ5)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq6 (  // WEST 13
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_6), .c2p_en(s_xa_dq_oe_o_6), .p2c(s_xa_dq_i_6), .pad(XA_DQ6)
   );
   sg13cmos5l_IOPadInOut16mA p_xa_dq7 (  // WEST 14
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xa_dq_o_7), .c2p_en(s_xa_dq_oe_o_7), .p2c(s_xa_dq_i_7), .pad(XA_DQ7)
   );
   (* keep *)
   sg13cmos5l_IOPadVdd p_vdd_1 (  // WEST 15
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadVss p_vss_1 (  // SOUTH 0
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq7 (  // SOUTH 1
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_7), .c2p_en(s_xb_dq_oe_o_7), .p2c(s_xb_dq_i_7), .pad(XB_DQ7)
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq6 (  // SOUTH 2
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_6), .c2p_en(s_xb_dq_oe_o_6), .p2c(s_xb_dq_i_6), .pad(XB_DQ6)
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq5 (  // SOUTH 3
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_5), .c2p_en(s_xb_dq_oe_o_5), .p2c(s_xb_dq_i_5), .pad(XB_DQ5)
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq4 (  // SOUTH 4
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_4), .c2p_en(s_xb_dq_oe_o_4), .p2c(s_xb_dq_i_4), .pad(XB_DQ4)
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dqs (  // SOUTH 5
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dqs_o), .c2p_en(s_xb_dqs_oe_o), .p2c(s_xb_dqs_i), .pad(XB_DQS)
   );
   sg13cmos5l_IOPadTriOut16mA p_xb_sclk (  // SOUTH 6
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_sclk_o), .c2p_en(s_xb_sclk_oe_o), .pad(XB_SCLK)
   );
   (* keep *)
   sg13cmos5l_IOPadIOVdd p_iovdd_2 (  // SOUTH 7
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadIOVss p_iovss_2 (  // SOUTH 8
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq3 (  // SOUTH 9
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_3), .c2p_en(s_xb_dq_oe_o_3), .p2c(s_xb_dq_i_3), .pad(XB_DQ3)
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq2 (  // SOUTH 10
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_2), .c2p_en(s_xb_dq_oe_o_2), .p2c(s_xb_dq_i_2), .pad(XB_DQ2)
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq1 (  // SOUTH 11
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_1), .c2p_en(s_xb_dq_oe_o_1), .p2c(s_xb_dq_i_1), .pad(XB_DQ1)
   );
   sg13cmos5l_IOPadInOut16mA p_xb_dq0 (  // SOUTH 12
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_dq_o_0), .c2p_en(s_xb_dq_oe_o_0), .p2c(s_xb_dq_i_0), .pad(XB_DQ0)
   );
   sg13cmos5l_IOPadTriOut16mA p_xb_cs0_n (  // SOUTH 13
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_cs_n_o_0), .c2p_en(s_xb_cs_oe_o), .pad(XB_CS0_N)
   );
   sg13cmos5l_IOPadTriOut16mA p_xb_cs1_n (  // SOUTH 14
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_xb_cs_n_o_1), .c2p_en(s_xb_cs_oe_o), .pad(XB_CS1_N)
   );
   sg13cmos5l_IOPadTriOut4mA p_mem_reset_b_n (  // SOUTH 15
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_mem_reset_b_n_o), .c2p_en(s_mem_reset_oe_o), .pad(MEM_RESET_B_N)
   );
   sg13cmos5l_IOPadOut4mA p_uart_tx (  // EAST 0
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_uart_tx_o), .pad(UART_TX)
   );
   sg13cmos5l_IOPadIn p_uart_rx (  // EAST 1
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .p2c(s_uart_rx_i), .pad(UART_RX)
   );
   sg13cmos5l_IOPadInOut30mA p_scl (  // EAST 2
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_scl_o), .c2p_en(s_scl_oe_o), .p2c(s_scl_i), .pad(SCL)
   );
   sg13cmos5l_IOPadInOut30mA p_sda (  // EAST 3
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_sda_o), .c2p_en(s_sda_oe_o), .p2c(s_sda_i), .pad(SDA)
   );
   (* keep *)
   sg13cmos5l_IOPadVdd p_vdd_2 (  // EAST 4
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadVss p_vss_2 (  // EAST 5
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadInOut4mA p_gpio4 (  // EAST 6
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_4), .c2p_en(s_gpio_oe_o_4), .p2c(s_gpio_i_4), .pad(GPIO4)
   );
   sg13cmos5l_IOPadInOut4mA p_gpio5 (  // EAST 7
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_5), .c2p_en(s_gpio_oe_o_5), .p2c(s_gpio_i_5), .pad(GPIO5)
   );
   (* keep *)
   sg13cmos5l_IOPadIOVdd p_iovdd_3 (  // EAST 8
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadIOVss p_iovss_3 (  // EAST 9
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadInOut4mA p_gpio6 (  // EAST 10
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_6), .c2p_en(s_gpio_oe_o_6), .p2c(s_gpio_i_6), .pad(GPIO6)
   );
   sg13cmos5l_IOPadInOut4mA p_gpio7 (  // EAST 11
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_7), .c2p_en(s_gpio_oe_o_7), .p2c(s_gpio_i_7), .pad(GPIO7)
   );
   sg13cmos5l_IOPadIn p_tck (  // EAST 12
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .p2c(s_tck_i), .pad(TCK)
   );
   sg13cmos5l_IOPadIn p_tms (  // EAST 13
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .p2c(s_tms_i), .pad(TMS)
   );
   sg13cmos5l_IOPadIn p_tdi (  // EAST 14
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .p2c(s_tdi_i), .pad(TDI)
   );
   sg13cmos5l_IOPadTriOut4mA p_tdo (  // EAST 15
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_tdo_o), .c2p_en(s_tdo_oe_o), .pad(TDO)
   );
   (* keep *)
   sg13cmos5l_IOPadVdd p_vdd_3 (  // NORTH 0
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadVss p_vss_3 (  // NORTH 1
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadInOut4mA p_gpio0 (  // NORTH 2
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_0), .c2p_en(s_gpio_oe_o_0), .p2c(s_gpio_i_0), .pad(GPIO0)
   );
   sg13cmos5l_IOPadInOut4mA p_gpio1 (  // NORTH 3
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_1), .c2p_en(s_gpio_oe_o_1), .p2c(s_gpio_i_1), .pad(GPIO1)
   );
   (* keep *)
   sg13cmos5l_IOPadIOVdd p_iovdd_4 (  // NORTH 4
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadIOVss p_iovss_4 (  // NORTH 5
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadVdd p_vdd_4 (  // NORTH 6
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadVss p_vss_4 (  // NORTH 7
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadIn p_clk (  // NORTH 8
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .p2c(s_clk_i), .pad(CLK)
   );
   sg13cmos5l_IOPadIn p_reset (  // NORTH 9
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .p2c(s_reset_i), .pad(RESET)
   );
   (* keep *)
   sg13cmos5l_IOPadIOVdd p_iovdd_5 (  // NORTH 10
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadIOVss p_iovss_5 (  // NORTH 11
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   sg13cmos5l_IOPadInOut4mA p_gpio2 (  // NORTH 12
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_2), .c2p_en(s_gpio_oe_o_2), .p2c(s_gpio_i_2), .pad(GPIO2)
   );
   sg13cmos5l_IOPadInOut4mA p_gpio3 (  // NORTH 13
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),
`endif
      .c2p(s_gpio_o_3), .c2p_en(s_gpio_oe_o_3), .p2c(s_gpio_i_3), .pad(GPIO3)
   );
   (* keep *)
   sg13cmos5l_IOPadVdd p_vdd_5 (  // NORTH 14
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );
   (* keep *)
   sg13cmos5l_IOPadVss p_vss_5 (  // NORTH 15
`ifdef USE_POWER_PINS
      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)
`endif
   );

   TAHX_SOC u_soc (
      .CLK_i(s_clk_i),
      .GPIO_OE_o({s_gpio_oe_o_7, s_gpio_oe_o_6, s_gpio_oe_o_5, s_gpio_oe_o_4, s_gpio_oe_o_3, s_gpio_oe_o_2, s_gpio_oe_o_1, s_gpio_oe_o_0}),
      .GPIO_i({s_gpio_i_7, s_gpio_i_6, s_gpio_i_5, s_gpio_i_4, s_gpio_i_3, s_gpio_i_2, s_gpio_i_1, s_gpio_i_0}),
      .GPIO_o({s_gpio_o_7, s_gpio_o_6, s_gpio_o_5, s_gpio_o_4, s_gpio_o_3, s_gpio_o_2, s_gpio_o_1, s_gpio_o_0}),
      .MEM_RESET_A_N_o(s_mem_reset_a_n_o),
      .MEM_RESET_B_N_o(s_mem_reset_b_n_o),
      .MEM_RESET_OE_o(s_mem_reset_oe_o),
      .RESET_i(s_reset_i),
      .SCL_OE_o(s_scl_oe_o),
      .SCL_i(s_scl_i),
      .SCL_o(s_scl_o),
      .SDA_OE_o(s_sda_oe_o),
      .SDA_i(s_sda_i),
      .SDA_o(s_sda_o),
      .TCK_i(s_tck_i),
      .TDI_i(s_tdi_i),
      .TDO_OE_o(s_tdo_oe_o),
      .TDO_o(s_tdo_o),
      .TMS_i(s_tms_i),
      .UART_RX_i(s_uart_rx_i),
      .UART_TX_o(s_uart_tx_o),
      .XA_CS_N_o({s_xa_cs_n_o_1, s_xa_cs_n_o_0}),
      .XA_CS_OE_o(s_xa_cs_oe_o),
      .XA_DQS_OE_o(s_xa_dqs_oe_o),
      .XA_DQS_i(s_xa_dqs_i),
      .XA_DQS_o(s_xa_dqs_o),
      .XA_DQ_OE_o({s_xa_dq_oe_o_7, s_xa_dq_oe_o_6, s_xa_dq_oe_o_5, s_xa_dq_oe_o_4, s_xa_dq_oe_o_3, s_xa_dq_oe_o_2, s_xa_dq_oe_o_1, s_xa_dq_oe_o_0}),
      .XA_DQ_i({s_xa_dq_i_7, s_xa_dq_i_6, s_xa_dq_i_5, s_xa_dq_i_4, s_xa_dq_i_3, s_xa_dq_i_2, s_xa_dq_i_1, s_xa_dq_i_0}),
      .XA_DQ_o({s_xa_dq_o_7, s_xa_dq_o_6, s_xa_dq_o_5, s_xa_dq_o_4, s_xa_dq_o_3, s_xa_dq_o_2, s_xa_dq_o_1, s_xa_dq_o_0}),
      .XA_SCLK_OE_o(s_xa_sclk_oe_o),
      .XA_SCLK_o(s_xa_sclk_o),
      .XB_CS_N_o({s_xb_cs_n_o_1, s_xb_cs_n_o_0}),
      .XB_CS_OE_o(s_xb_cs_oe_o),
      .XB_DQS_OE_o(s_xb_dqs_oe_o),
      .XB_DQS_i(s_xb_dqs_i),
      .XB_DQS_o(s_xb_dqs_o),
      .XB_DQ_OE_o({s_xb_dq_oe_o_7, s_xb_dq_oe_o_6, s_xb_dq_oe_o_5, s_xb_dq_oe_o_4, s_xb_dq_oe_o_3, s_xb_dq_oe_o_2, s_xb_dq_oe_o_1, s_xb_dq_oe_o_0}),
      .XB_DQ_i({s_xb_dq_i_7, s_xb_dq_i_6, s_xb_dq_i_5, s_xb_dq_i_4, s_xb_dq_i_3, s_xb_dq_i_2, s_xb_dq_i_1, s_xb_dq_i_0}),
      .XB_DQ_o({s_xb_dq_o_7, s_xb_dq_o_6, s_xb_dq_o_5, s_xb_dq_o_4, s_xb_dq_o_3, s_xb_dq_o_2, s_xb_dq_o_1, s_xb_dq_o_0}),
      .XB_SCLK_OE_o(s_xb_sclk_oe_o),
      .XB_SCLK_o(s_xb_sclk_o),
      .I2C_RAPPEL_o()
   );

endmodule
