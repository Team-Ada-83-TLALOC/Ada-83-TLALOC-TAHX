# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
"""Greffon LibreLane de la puce TAHX : etape TAHX.ReparerHorloge.

LibreLane charge seul les paquets librelane_plugin_* trouves dans sys.path ; avec
`python3 -m librelane` lance depuis pnr_InO/puce, le dossier courant y est. Controle :
`python3 -m librelane --version` affiche « Discovered plugins: librelane_plugin_tahx ».

TAHX.ReparerHorloge est inseree juste apres OpenROAD.CTS par generer_puce.py
(meta.substituting_steps, "+OpenROAD.CTS"). Le cts.tcl de LibreLane appelle
repair_clock_nets AVANT la legalisation : les tampons poses sur la ligne droite, en
travers des macros, sont ensuite repousses au bord de la macro (jusqu'a 940 um le
5 decembre) et plus rien ne recoupe les fils d'horloge (nets de 1 000 a 1 800 um,
0,77 pF, 1,1 ns d'ecart entre feuilles voisines, hold ; passation § 5.18). Cette etape
relance repair_clock_nets sur les positions legalisees, puis legalise,
TAHX_HORLOGE_TOURS fois, et ecrit a chaque tour les nets d'horloge les plus longs.
"""
import os
from decimal import Decimal

from librelane.config import Variable
from librelane.steps.step import Step
from librelane.steps.openroad import OpenROADStep
from librelane.steps.common_variables import dpl_variables

__version__ = "1"


@Step.factory.register()
class ReparerHorloge(OpenROADStep):
    """
    Recoupe les fils d'horloge longs apres la legalisation de la CTS
    (repair_clock_nets puis placement detaille, plusieurs tours).
    """

    id = "TAHX.ReparerHorloge"
    name = "Fils d'horloge recoupes apres legalisation"

    config_vars = (
        OpenROADStep.config_vars
        + dpl_variables
        + [
            Variable(
                "TAHX_HORLOGE_FIL_MAX",
                Decimal,
                "Longueur maximale d'un fil d'horloge pour repair_clock_nets "
                "(comme CTS_CLK_MAX_WIRE_LENGTH), sur les positions legalisees.",
                default=1000,
                units="µm",
            ),
            Variable(
                "TAHX_HORLOGE_TOURS",
                int,
                "Nombre de tours repair_clock_nets puis placement detaille.",
                default=3,
            ),
        ]
    )

    def get_script_path(self):
        return os.path.join(
            os.path.dirname(os.path.abspath(__file__)), "reparer_horloge.tcl"
        )
