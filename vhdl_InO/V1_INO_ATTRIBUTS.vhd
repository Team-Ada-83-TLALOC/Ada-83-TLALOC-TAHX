library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
------------------------------------------------------------------------------------------------------------------------
-- SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
-- SPDX-License-Identifier: GPL-3.0-or-later
------------------------------------------------------------------------------------------------------------------------
--
use work.TAHX_1_ISA.all;
use work.MEMORY_TYPES.all;
use work.INO_PADDR.all;
use work.INO_PORTS_PA.all;

        --------------------------------------------------------------------------------
        -- INO_ATTRIBUTS : attributs memoire et port de registres R_*, devant le port EXEC
        --   du cache de donnees (ARCHI_SOC_TAHX.md § 2.2, § 3, § 4.3, § 6). Logique de
        --   liaison de TAHX_1 : aucune macro ne change.
        --
        -- Deux sources : le coeur (requetes EXEC) et, coeur arrete, le debogueur (G_*,
        -- ARCHI § 6 : par le cache, il voit les lignes sales). Une requete a la fois :
        -- la suivante n'est acceptee qu'apres la reponse de la precedente (le cache n'en
        -- sert de toute facon qu'une ; l'ordre des reponses du cache et des registres est
        -- ainsi garanti).
        --
        -- ATTR_EN_i = 0 : comportement d'origine (outside = adresse non realisable, pas
        -- de port R_*), pour les bancs et la plateforme N3. ATTR_EN_i = 1 (TAHX_SOC) :
        --   0xF000_0000 - 0xF00F_FFFF  -> R_* (R_ADDR_o : decalage sur 20 bits)
        --   fenetres 0..3 (bits 31..28) -> cache, outside = 1 si :
        --     selection absente (TYPE = 00), decalage >= 2 ** SIZE, ecriture vers une flash
        --     (TYPE = 01), ou, pour le coeur seulement, adresse < 2 ** NULL_GUARD
        --     (NULL_GUARD /= 0) ;
        --   toute autre adresse         -> cache, outside = 1 (faute 132 sans acces).
        -- Selection : fenetres 0, 1 port A (echangees si BOOT_SEL_i = 1, comme SOC_DECODE),
        -- 2, 3 port B. CS_TYPE_i : 2 bits par selection (A0, A1, B0, B1 de bas en haut),
        -- CS_SIZE_i : 5 bits par selection, depuis les registres des ports xSPI.
        -- Seule l'adresse de debut est comparee a SIZE.
        --
        -- Timing (STA de la puce, 21 novembre) : l'adresse sort tard des macros (system :
        -- 22 ns sur 27,5 au coin lent) et READY revient au coeur dans le meme cycle. Ni la
        -- validite vue par le cache ni READY ne dependent donc de l'adresse : toute
        -- requete est presentee au cache ; une requete vers R_* l'est avec outside = 1 (le
        -- cache repond faute 132 au cycle suivant, sans acces, et cette reponse est
        -- ignoree) et part aussi vers R_*. READY = READY du cache et de R_* (R_* est pret
        -- au repos). La requete suivante attend les deux reponses.
        --
        -- outside (deuxieme STA, 21 novembre : -3,90 ns, decodage de 13 etages entre
        -- l'adresse et le cache, setup 1,39 ns) : la configuration (TYPE, SIZE,
        -- BOOT_SEL, NULL_GUARD) est mise en masques dans des bascules, un cycle plus
        -- tard ; par requete, il ne reste que des ET / OU de l'adresse avec ces masques,
        -- les quatre fenetres en parallele, puis un choix par les bits 29..28. Une
        -- configuration change donc un cycle apres ses registres (elle passe par R_*,
        -- dont la reponse prend plus longtemps).
        --------------------------------------------------------------------------------

entity INO_ATTRIBUTS is
   port (
      CLK_i         : in  std_logic;
      RESET_i       : in  std_logic;

      ATTR_EN_i     : in  std_logic;
      CS_TYPE_i     : in  std_logic_vector( 7 downto 0 );
      CS_SIZE_i     : in  std_logic_vector( 19 downto 0 );
      BOOT_SEL_i    : in  std_logic;
      NULL_GUARD_i  : in  unsigned( 4 downto 0 );
      HALTED_i      : in  std_logic;

      -- coeur
      C_REQ_i       : in  mem_request_t;
      C_READY_o     : out std_logic;
      C_RSP_o       : out mem_response_t;

      -- debogueur (adresse physique sur 32 bits)
      G_REQ_i       : in  std_logic;
      G_WRITE_i     : in  std_logic;
      G_ADDR_i      : in  unsigned( 31 downto 0 );
      G_SIZE_i      : in  unsigned( 1 downto 0 );
      G_WDATA_i     : in  word64_t;
      G_READY_o     : out std_logic;
      G_RSP_o       : out mem_response_t;

      -- cache de donnees, port EXEC
      DC_REQ_o      : out exec_mem_request_pa_t;
      DC_READY_i    : in  std_logic;
      DC_RSP_i      : in  mem_response_t;

      -- registres
      R_REQ_o       : out std_logic;
      R_WRITE_o     : out std_logic;
      R_ADDR_o      : out unsigned( 19 downto 0 );
      R_SIZE_o      : out unsigned( 1 downto 0 );
      R_WDATA_o     : out word64_t;
      R_READY_i     : in  std_logic;
      R_RVALID_i    : in  std_logic;
      R_RDATA_i     : in  word64_t;
      R_FAULT_i     : in  std_logic
   );
end entity INO_ATTRIBUTS;

architecture RTL of INO_ATTRIBUTS is

   signal dbg       : std_logic;                                 -- source choisie : debogueur
   signal req       : mem_request_t;
   signal vers_r    : std_logic;
   signal hors      : std_logic;
   signal attente   : std_logic;                                 -- une reponse au moins est attendue
   signal att_dc    : std_logic;                                 -- reponse du cache attendue
   signal att_rr    : std_logic;                                 -- reponse de R_* attendue
   signal att_r     : std_logic;                                 -- requete en cours vers R_*
   signal att_dbg   : std_logic;                                 -- ... venue du debogueur
   signal pret, pret_dest : std_logic;
   signal r_pret    : std_logic;                                 -- R_* pret (sans R_* : toujours)
   signal acc       : std_logic;
   signal rsp       : mem_response_t;
   signal rsp_v, rsp_f : std_logic;

   -- masques de la configuration (bascules), par fenetre 0..3 (bits 29..28 de
   -- l'adresse, apres l'echange de BOOT_SEL)
   type masques_t is array( 0 to 3 ) of std_logic_vector( 27 downto 0 );
   signal m_loin    : masques_t;                                 -- bits k >= SIZE (doivent etre nuls)
   signal m_abs     : std_logic_vector( 3 downto 0 );            -- selection absente
   signal m_flash   : std_logic_vector( 3 downto 0 );            -- flash (ecriture refusee)
   signal m_garde   : std_logic_vector( 31 downto 0 );           -- bits k >= NULL_GUARD
   signal m_garde_on : std_logic;                                -- NULL_GUARD /= 0

begin

   -- source : le debogueur, coeur arrete seulement
   dbg <= HALTED_i and G_REQ_i;
   req <= ( valid => G_REQ_i, write => G_WRITE_i, probe => '0',
            address => x"00000000" & G_ADDR_i, size => G_SIZE_i, wdata => G_WDATA_i )
          when dbg = '1' else C_REQ_i;

   MASQUES : process( CLK_i )
      variable sel    : natural range 0 to 3;
      variable typ    : std_logic_vector( 1 downto 0 );
      variable taille : natural range 0 to 31;
      variable ng     : natural range 0 to 31;
   begin
      if rising_edge( CLK_i ) then
         for w in 0 to 3 loop
            sel := w;
            if w < 2 and BOOT_SEL_i = '1' then sel := 1 - w; end if;
            case sel is
               when 0 =>      typ := CS_TYPE_i( 1 downto 0 ); taille := to_integer( unsigned( CS_SIZE_i( 4 downto 0 ) ) );
               when 1 =>      typ := CS_TYPE_i( 3 downto 2 ); taille := to_integer( unsigned( CS_SIZE_i( 9 downto 5 ) ) );
               when 2 =>      typ := CS_TYPE_i( 5 downto 4 ); taille := to_integer( unsigned( CS_SIZE_i( 14 downto 10 ) ) );
               when others => typ := CS_TYPE_i( 7 downto 6 ); taille := to_integer( unsigned( CS_SIZE_i( 19 downto 15 ) ) );
            end case;
            for k in 0 to 27 loop
               if k >= taille then m_loin( w )( k ) <= '1'; else m_loin( w )( k ) <= '0'; end if;
            end loop;
            if typ = "00" then m_abs( w ) <= '1'; else m_abs( w ) <= '0'; end if;
            if typ = "01" then m_flash( w ) <= '1'; else m_flash( w ) <= '0'; end if;
         end loop;
         ng := to_integer( NULL_GUARD_i );
         for k in 0 to 31 loop
            if k >= ng then m_garde( k ) <= '1'; else m_garde( k ) <= '0'; end if;
         end loop;
         if ng /= 0 then m_garde_on <= '1'; else m_garde_on <= '0'; end if;
      end if;
   end process;

   DECODAGE : process( all )
      variable a     : address_t;
      variable viol  : std_logic_vector( 3 downto 0 );
      variable loin  : std_logic;
      variable haut  : std_logic;
      variable garde : std_logic;
   begin
      a := req.address;
      -- les quatre fenetres en parallele
      for w in 0 to 3 loop
         loin := '0';
         for k in 0 to 27 loop
            loin := loin or ( a( k ) and m_loin( w )( k ) );
         end loop;
         viol( w ) := m_abs( w ) or ( m_flash( w ) and req.write ) or loin;
      end loop;
      -- zone de garde contre null : coeur seulement, adresse < 2 ** NULL_GUARD
      haut := '0';
      for k in 0 to 31 loop
         haut := haut or ( a( k ) and m_garde( k ) );
      end loop;
      garde := m_garde_on and not dbg and not haut;
      vers_r <= '0';
      hors   <= '0';
      if not PA_OK( a ) then
         hors <= '1';
      elsif ATTR_EN_i = '1' then
         if a( 31 downto 20 ) = x"F00" then
            vers_r <= '1';
         elsif a( 31 downto 30 ) /= "00" then
            hors <= '1';                                         -- fenetre non attribuee
         else
            case a( 29 downto 28 ) is
               when "00"   => hors <= viol( 0 ) or garde;
               when "01"   => hors <= viol( 1 ) or garde;
               when "10"   => hors <= viol( 2 ) or garde;
               when others => hors <= viol( 3 ) or garde;
            end case;
         end if;
      end if;
   end process;

   -- requetes (aucune tant qu'une reponse est attendue) ; le cache voit toutes les
   -- requetes, celles vers R_* avec outside = 1 (en-tete)
   attente  <= att_dc or att_rr;
   r_pret   <= R_READY_i or not ATTR_EN_i;                       -- R_READY_i vaut 0 par defaut dans TAHX_1
   DC_REQ_o <= ( valid => req.valid and not attente and r_pret, write => req.write,
                 probe => req.probe, outside => hors or vers_r,
                 address => req.address( PA_BITS - 1 downto 0 ), size => req.size,
                 wdata => req.wdata );
   R_REQ_o   <= req.valid and not attente and vers_r and DC_READY_i;   -- prise par les deux ou aucun
   R_WRITE_o <= req.write;
   R_ADDR_o  <= req.address( 19 downto 0 );
   R_SIZE_o  <= req.size;
   R_WDATA_o <= req.wdata;

   pret_dest <= r_pret and DC_READY_i;
   pret <= pret_dest and not attente;
   acc  <= pret and req.valid;
   C_READY_o <= pret and not dbg;
   G_READY_o <= pret and dbg;

   -- reponses, vers la source de la requete en attente ; celle du cache est ignoree
   -- pour une requete vers R_* ; rdata passe sans masque (lue avec valid seulement)
   -- rdata par OU, sans multiplexeur (STA de la puce, 22 novembre : donnee chargee
   -- cache -> entier -> stack a -0,19 ns, dont 0,44 ns de mux2) : la donnee du cache
   -- est nulle hors reponse et pour une faute (INO_DCACHE_CORE : NO_MEM_RESPONSE, et
   -- result remis a 0 a l'acceptation ; outside donne une faute), celle de R_* est
   -- masquee ici par R_RVALID ; les deux ne portent jamais une donnee au meme cycle.
   rsp_v <= R_RVALID_i when att_r = '1' else DC_RSP_i.valid;
   rsp_f <= R_FAULT_i  when att_r = '1' else DC_RSP_i.fault;
   rsp   <= ( valid => rsp_v, rdata => DC_RSP_i.rdata or ( R_RDATA_i and ( R_RDATA_i'range => R_RVALID_i ) ),
              fault => rsp_f );
   C_RSP_o <= ( valid => rsp.valid and not att_dbg, rdata => rsp.rdata, fault => rsp.fault and not att_dbg );
   G_RSP_o <= ( valid => rsp.valid and att_dbg,     rdata => rsp.rdata, fault => rsp.fault and att_dbg );

   SEQUENTIEL : process( CLK_i )
   begin
      if rising_edge( CLK_i ) then
         if RESET_i = '1' then
            att_dc <= '0'; att_rr <= '0'; att_r <= '0'; att_dbg <= '0';
         elsif attente = '0' then
            if acc = '1' then
               att_dc <= '1'; att_rr <= vers_r; att_r <= vers_r; att_dbg <= dbg;
            end if;
         else
            if DC_RSP_i.valid = '1' then att_dc <= '0'; end if;
            if R_RVALID_i = '1' then att_rr <= '0'; end if;
         end if;
      end if;
   end process;

end architecture RTL;
