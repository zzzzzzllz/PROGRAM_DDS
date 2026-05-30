from pathlib import Path
import re
import unittest


PROJECT_ROOT = Path(__file__).resolve().parents[1]
PLL_WRAPPER = PROJECT_ROOT / "fpga" / "rtl" / "pll_50_to_100_stub.v"
TOP_DDS = PROJECT_ROOT / "fpga" / "rtl" / "top_dds.v"
QSF = PROJECT_ROOT / "top_dds.qsf"
SDC = PROJECT_ROOT / "top_dds.sdc"


class PllWrapperTest(unittest.TestCase):
    def test_pll_wrapper_matches_fpga_fre_style(self):
        source = PLL_WRAPPER.read_text(encoding="utf-8")

        self.assertIn("`ifdef SIM", source)
        self.assertIn("pll_50_to_100_ip", source)
        self.assertIn("forever #5", source)
        self.assertRegex(source, re.compile(r"\breg\s+sim_clk\b"))
        self.assertRegex(source, re.compile(r"\binput\s+wire\s+rst\b"))
        self.assertIn("always @(posedge inclk0 or posedge rst)", source)
        self.assertIn(".areset   (rst)", source)
        self.assertIn(".inclk0   (inclk0)", source)
        self.assertIn(".c0       (c0)", source)
        self.assertNotIn(".refclk", source)
        self.assertNotIn(".outclk_0", source)
        self.assertNotIn("assign c0 = inclk0", source)

    def test_top_resets_pll_like_fpga_fre(self):
        source = TOP_DDS.read_text(encoding="utf-8")

        self.assertIn(".rst(~rst_n)", source)

    def test_quartus_project_references_pll_ip_and_sdc(self):
        source = QSF.read_text(encoding="utf-8")

        self.assertIn(
            "set_global_assignment -name QIP_FILE fpga/ip/pll_50_to_100_ip/pll_50_to_100_ip.qip",
            source,
        )
        self.assertIn("set_global_assignment -name SDC_FILE top_dds.sdc", source)

    def test_sdc_derives_pll_clock_from_50mhz_input(self):
        source = SDC.read_text(encoding="utf-8")

        self.assertIn("create_clock -name clk_50m -period 20.000 [get_ports clk_50m]", source)
        self.assertIn("derive_pll_clocks", source)
        self.assertIn("derive_clock_uncertainty", source)


if __name__ == "__main__":
    unittest.main()
