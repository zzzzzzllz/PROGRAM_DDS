# DDS 信号发生器软件部分制作方案

## 1. 软件交付目标

软件端按验收优先级拆成两块：

- FPGA：负责 DDS 波形合成、AM/FM/ASK/PSK 调制、双通道波形输出、DAC 数据时序。
- MCU：负责矩阵键盘/OLED、参数输入、模式切换、把控制参数发给 FPGA。

优先目标不是一开始把所有发挥项堆完，而是先把基本要求稳定拿满：

1. 100Hz~10MHz 正弦输出。
2. 频率 100Hz 步进。
3. 频率相对误差 <0.01%。
4. 50 欧负载 Vopp 达标这部分主要依赖硬件，但软件要保证 DAC 码值满幅且不削顶。

## 2. 推荐总体架构

```text
矩阵键盘/OLED
    |
   MCU
    | UART 控制帧
    v
FPGA 控制寄存器
    |
    +-- CH1 DDS 正弦核心 -> 模式调制 -> DAC1
    |
    +-- CH2 DDS 固定/比例正弦 -> DAC2 或第二路输出
    |
    +-- 基带序列发生器 -> ASK/PSK 调制 + 基带观察引脚
```

FPGA 不做复杂菜单控制，MCU 不直接参与高速波形计算。这样职责清晰，调试时也容易定位问题。

## 3. FPGA 模块划分

### 3.1 DDS 正弦核心

核心模块：

- `phase_accumulator`：相位累加器。
- `sine_rom`：正弦查找表，建议 4096 点，内部 16 位或匹配 DAC 的 14 位。
- `dds_core`：输入频率控制字 FTW，输出 signed sine 和 DAC unsigned code。

推荐使用标准 DDS 公式：

```text
FTW = round(f_out * 2^N / f_clk)
f_out = FTW * f_clk / 2^N
```

若主时钟是 100MHz，建议相位累加器 `N >= 32`。32 位时频率分辨率约 `100MHz / 2^32 = 0.023Hz`，足够满足 100Hz 步进和 <0.01% 误差。ROM 地址取相位累加器高 12 位即可。

### 3.2 基本正弦模式

寄存器：

- `mode = SINE`
- `ch1_ftw`
- `ch1_amp`，默认满幅，调试时可降低避免模拟端削顶。

验收表固定会看：

- 范围：100Hz、100kHz、10MHz。
- 步进：200Hz、10.1kHz、1.001MHz。
- 误差：1kHz、1MHz、10MHz。

所以程序里建议预留快捷频点，方便验收时一键切换。

### 3.3 AM 调幅模式

要求：

- 载波 1MHz~10MHz。
- 调制度 10%~100%，步进 10%。
- 调制信号 1kHz 正弦，由 FPGA 自己产生。

实现：

```text
carrier = sin(fc)
mod = sin(1kHz)
envelope = 1.0 + ma * mod
out = carrier * envelope
```

工程上不要直接拿 unsigned ROM 输出相乘。先把正弦从 DAC 码值转成 signed 中心化数据，再做乘法，最后加回 DAC 中点。

建议流水：

```text
carrier_signed
mod_signed
ma_scale = 10..100
envelope = MID + mod_signed * ma_scale / 100
am_signed = carrier_signed * envelope >> scale
dac_code = am_signed + DAC_MID
```

验收点：

- 1MHz、100%。
- 5.5MHz、10%。
- 10MHz、70%。

### 3.4 FM 调频模式

要求：

- 载波 100kHz~10MHz。
- 最大频偏 5kHz 或 10kHz，可切换。
- 调制信号 1kHz 正弦。

实现思路：FM 不是改输出幅度，而是让相位步进随 1kHz 调制波变化。

```text
instant_ftw = carrier_ftw + mod_signed * deviation_ftw / FULL_SCALE
phase = phase + instant_ftw
out = sin(phase)
```

验收点：

- 100kHz，频偏 10kHz。
- 1.5MHz，频偏 5kHz。
- 10MHz，频偏 5kHz。

### 3.5 ASK/PSK 模式

要求：

- 100kHz 固定载波。
- 10kbps 二进制基带序列。
- 基带序列需要单独输出，供示波器双通道观察。

实现：

- `baseband_gen`：用分频器产生 10kbps 码元节拍，用 LFSR 或固定序列产生 bit。
- ASK：bit=1 输出载波，bit=0 输出低幅度或 0 幅度。
- PSK：bit=0 正相载波，bit=1 反相载波，即相位加 π 或直接取负 signed sine。
- `baseband_out_pin`：同步输出当前 bit。

### 3.6 第二路 10kHz 正弦

发挥要求要观察李萨如图形：

- 第二路固定 10kHz。
- 第一/第二路可配置 1:1、1:2。

软件上做一个独立 `dds_core_ch2`。如果硬件有第二个 DAC，就直接输出；如果硬件只有一个高速 DAC，需要提前和硬件组确认第二路如何输出，否则这一项无法靠软件单独补齐。

## 4. MCU 软件模块

### 4.1 菜单与输入

OLED 显示建议包含：

- 当前模式：SINE / AM / FM / ASK / PSK / Lissajous。
- CH1 频率。
- AM 调制度。
- FM 频偏。
- 输出幅度档位。
- 当前是否已下发到 FPGA。

矩阵键盘建议支持：

- 数字输入频率。
- 上/下调节，默认 100Hz 步进。
- 模式切换。
- AM 调制度 10% 步进。
- FM 频偏 5k/10k 切换。
- 验收快捷频点。

### 4.2 UART 控制协议

可以沿用讲解 PPT 的思路：一帧 6 字节，3 字节有效数据 + `24'hffffff` 帧尾。

建议把 3 字节有效数据解释为：

```text
data[7:0]   = register address
data[23:8]  = register value
tail        = 0xFF 0xFF 0xFF
```

因为频率控制字通常需要 32 位，建议拆成多个寄存器，并使用 `COMMIT` 避免半更新：

```text
0x01 MODE
0x02 CH1_FTW_LO
0x03 CH1_FTW_HI
0x04 CH1_AMP
0x05 AM_DEPTH
0x06 FM_DEV_SEL
0x07 CH2_FTW_LO
0x08 CH2_FTW_HI
0x09 BASEBAND_ENABLE
0x0F COMMIT
```

MCU 每次参数变化后：

1. 计算 FTW。
2. 分多帧写寄存器。
3. 最后写 `COMMIT=1`。
4. OLED 显示当前参数。

## 5. 制作顺序

### 第一阶段：只做纯正弦，先拿基本分

1. 生成正弦 `.mif` / ROM 初始化文件。
2. 写 `dds_core`，仿真确认相位累加和 ROM 地址变化正确。
3. 固定频率输出 1kHz、100kHz、1MHz、10MHz。
4. 接 DAC 后看波形，确认码值没有削顶。
5. MCU 下发频率，OLED 显示频率。
6. 跑验收表基本要求全部频点。

### 第二阶段：做 UI 和验收快捷操作

1. MCU 支持数字输入和 100Hz 步进。
2. 加快捷频点：100Hz、200Hz、1kHz、10.1kHz、100kHz、1MHz、1.001MHz、10MHz。
3. FPGA 加幅度档位，便于配合硬件调运放不削顶。

### 第三阶段：做 AM/FM

1. 复用 DDS 产生 1kHz 调制正弦。
2. 先仿真 AM 包络，再上板。
3. FM 先在低频载波下观察频谱，再跑 10MHz。
4. MCU 菜单加入 AM 深度和 FM 频偏。

### 第四阶段：做 ASK/PSK

1. 先输出 10kbps 基带观察信号。
2. 加 100kHz 载波。
3. ASK 先做，因为更容易观察。
4. PSK 再做，用示波器对比基带和相位翻转。

### 第五阶段：第二通道和加分项

1. 第二路 10kHz DDS。
2. 支持 1:1、1:2 快捷比例。
3. 额外加分：实时显示模式和频率、任意频率键盘输入、串口回读当前 FPGA 状态。

## 6. 仿真和调试清单

FPGA 仿真：

- FTW 计算后的频率误差。
- 100Hz、1kHz、1MHz、10MHz 的相位累加行为。
- signed/unsigned 乘法结果。
- AM 调制度 10%、70%、100%。
- FM 频偏 5kHz、10kHz。
- ASK/PSK 码元速率 10kbps。
- UART 帧解析、寄存器写入、COMMIT 生效。

上板测试：

- 先测 FPGA 数字 DAC 数据是否变化。
- 再测 DAC 输出空载波形。
- 再接滤波器、运放。
- 最后接 50 欧负载测 Vopp。

验收前准备一张频点表，逐项记录理论值、示波器读数、相对误差和 Vopp。

## 7. 最大风险点

- 10MHz 正弦在 100MHz 采样下每周期只有 10 个采样点，模拟滤波和布线会明显影响波形。
- AM/FM 乘法链路容易因为 signed/unsigned 写错导致波形畸变。
- 高频下 FPGA 时序压力大，乘法和模式选择要打拍流水。
- DAC 位宽、ROM 位宽、运放放大倍数不匹配会导致削顶。
- 第二路 10kHz 需要硬件输出通道支持，不能只靠软件凭空实现。

## 8. 建议优先级

按分数和风险，建议顺序是：

1. 基本正弦 + 频率精度 + 100Hz 步进。
2. MCU 控制/OLED 显示。
3. 满幅正弦配合硬件调到 6V±1V。
4. AM。
5. FM。
6. ASK/PSK。
7. 第二通道李萨如。
8. 其他加分功能。
