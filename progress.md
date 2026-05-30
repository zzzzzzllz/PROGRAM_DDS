# 进度记录

## 2026-05-22
- 已读取技能说明：`using-superpowers`、`planning-with-files-zh`、`Presentations`。
- 已列出项目目录，发现 4 个 PDF 材料。
- 尝试使用 PyMuPDF 提取 PDF 文本失败，原因是当前 Python 环境未安装 `fitz`。
- 已确认当前环境存在 `pypdf`，并且系统有 `pdftotext.exe` 可用，下一步改用这些工具提取正文。
- 已使用 `pdftotext` 将 4 个 PDF 转成 `extracted_text/*.txt`。
- 已识别题目要求、测试记录与评分表、DDS 软件讲解、硬件测试注意事项四类材料。
- 已提炼软件端验收点：DDS 正弦、频率步进与精度、AM/FM、ASK/PSK、第二通道 10kHz、MCU 控制显示与 UART 通信。
- 已创建 `software_plan.md`，按软件交付目标、FPGA 模块、MCU 模块、UART 协议、制作顺序和调试清单组织方案。
- 已核对 `software_plan.md`，确认覆盖基本正弦、AM/FM、ASK/PSK、UART、李萨如和验收频点。
- 用户确认按“验收闭环优先”路线继续，硬件基线为 EP4CE6F17C8/50MHz、MSPM0G3519 EVM、默认 DAC904 14 位并口。
- 已写入设计规格：`docs/superpowers/specs/2026-05-22-dds-first-loop-design.md`。
- 已按 `writing-plans` 技能写入实施计划：`docs/superpowers/plans/2026-05-22-dds-first-loop-implementation.md`。
- 实施计划已完成自审：覆盖 SINE 首闭环、FTW、UART、FPGA 模块、MCU 模块和联调文档；占位词扫描通过。
- 用户要求后续测试避免大规模仿真，尽量使用最小测试或交由用户测试。
- Task 1 已完成并通过规格/代码质量 review：`tools/dds_math.py`、`tests/test_dds_math.py`，Python 小单元测试 6 项通过。
- Task 2 在中断恢复后确认已生成 `tools/gen_sine_rom.py`、`fpga/generated/sine_rom_4096x14.v`、`fpga/generated/sine_4096x14.mif`；已做最小静态抽样和 Python 小单元测试。
- Task 3 已完成并通过 review：`fpga/rtl/dds_core.v`、`fpga/rtl/ctrl_regs.v`、`fpga/sim/tb_ctrl_regs.v`。按用户要求未运行 HDL 仿真，只修复了 testbench 非阻塞赋值采样时序问题。
- Task 4 已完成并通过 review：`fpga/rtl/uart_rx_frame.v`、`fpga/rtl/dac904_parallel_out.v`。关键修复包括 UART RX 双触发同步、起止位校验、固定 6 字节候选帧解析、有效寄存器地址门控、参数化计数器宽度，以及 DAC 数据在转发时钟相反沿更新。
- Task 5 已完成并通过 review：`fpga/rtl/top_dds.v`、`fpga/rtl/pll_50_to_100_stub.v`。关键修复包括 100MHz 时钟域复位异步拉低/同步释放，以及明确 PLL stub 不能用于硬件频率/时序测试，必须在 Quartus 中替换为真实 50MHz->100MHz PLL。
