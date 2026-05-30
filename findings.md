# 项目材料发现

## 已知文件
- `5a6cebecf735009970a33f9baeb2adff.pdf`
- `5bcb2972681b3fbcb60d300852353345.pdf`
- `757ad480c3192dd5d38aeb71753cefc6.pdf`
- `a9832f285a7ca76ad59be4924b2b0596.pdf`

## 初步判断
- `5bcb2972681b3fbcb60d300852353345.pdf`：题目与评分标准。
- `757ad480c3192dd5d38aeb71753cefc6.pdf`：测试记录与评分表。
- `5a6cebecf735009970a33f9baeb2adff.pdf`：DDS/AM/FM/FPGA 与 MCU 通信讲解。
- `a9832f285a7ca76ad59be4924b2b0596.pdf`：硬件布局、DAC、滤波器、运放、测试注意事项讲解。

## 待提取
- 项目：2020 年武汉大学电子设计竞赛题目 B，DDS 信号发生器。
- 基本要求：100Hz~10MHz 正弦输出；频率步进 100Hz；频率相对误差 <0.01%；50 欧负载 Vopp>=2V 且无明显失真。
- 发挥要求：6V±1V 正弦；AM；FM；100kHz 载波的 ASK/PSK；另一路 10kHz 正弦输出用于李萨如；其他加分功能。
- 验收固定关注点：100Hz、100kHz、10MHz；200Hz、10.1kHz、1.001MHz；1kHz/1MHz/10MHz 三点误差和负载峰峰值。
- AM 验收：载波 1MHz/5.5MHz/10MHz，调制度 100%/10%/70%，调制信号 1kHz，测载波频率、Vmax/Vmin、包络周期、调制度。
- FM 验收：载波 100kHz/1.5MHz/10MHz，频偏 10kHz/5kHz/5kHz，调制信号 1kHz，测载波频率、最大频偏、FFT 谱线间距。
- ASK/PSK 验收：100kHz 载波，10kbps 基带序列，基带序列需另一路输出便于双通道示波器观察。
- 讲解材料建议：FPGA 做 DDS/调制流水，MCU 做控制、键盘、OLED 显示；推荐 FPGA 与 MCU 用全双工 UART，示例帧 6 字节，3 字节有效数据加 24'hffffff 帧尾，低 8 位地址、高 16 位值。
- DDS 实现提示：常用主时钟 100MHz，正弦 ROM 4096 深、16 位宽；频率控制字可用定点数换算。
