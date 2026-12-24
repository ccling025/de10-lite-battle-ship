# DE10-Lite FPGA 海戰棋 (Battleship) P1 增量系統規格書

## 1. P1 系統總覽與擴充目標

本規格書（`p1_battleship_spec-v3.md`）基於已通過驗證之 P0 核心海戰棋系統，定義 P1 階段之功能擴充、軟硬體介面變動、狀態機增量與 8 人分工規劃。

P1 開發原則為：**完全向下相容 P0 核心架構，極小化主控狀態機（`main_fsm`）與雙棋盤記憶體（`board_mem`）之結構改動，善用閒置 I/O 與 GPIO 排針**。

### 1.1 P1 延伸功能組合（5 大升級重點）
1. **P1-1 智慧追蹤 AI（Hunt & Target AI）**：AI 於隨機開火擊中船隻後切換為追擊模式，優先試探上下左右鄰格直到擊沉標的。
2. **P1-2 一鍵隨機佈船（One-Key Auto Placement）**：佈船階段允許玩家按 `KEY[1]` 呼叫現有 AI 隨機佈船邏輯，數十奈秒內完成全盤佈陣。
3. **P1-3 GPIO 外接方向鍵控制（External D-Pad）**：2×20 GPIO 外接 4 顆微動按鈕，提升游標移動操控手感，`input_ctrl.v` 內建防彈跳與同步。
4. **P1-4 戰術道具技能系統（Tactical Skill System）**：對戰階段支援冷卻制「十字 5 格轟炸」與「3×3 雷達掃描」，`LEDR[7:3]` 即時顯示技能充能與冷卻狀態。
5. **P1-5 畫面與視覺升級（VGA Visual Enhancements）**：12-bit RGB 復古海戰配色優化、格子邊框高亮、技能範圍預覽框繪製。

---

## 2. 核心功能規格與硬體邏輯細節

### 2.1 P1-1 Hunt & Target 追蹤 AI（`ai_engine.v`）
- **運作機制**：
  - **Hunt 模式（隨機搜尋）**：預設狀態，利用 8-bit LFSR 產生座標，並經 `board_mem` 讀取埠 3 檢查玩家盤是否為未開火格（`CELL_EMPTY` 或 `CELL_SHIP`）。
  - **Target 模式（重點追擊）**：當開火回傳結果為 `CELL_HIT` 時，鎖存該命中座標 $(X_0, Y_0)$，並將其上下左右相鄰 4 格推入探索目標隊列（FIFO）。後續 AI 優先由 FIFO 提取目標試探；若 4 格皆無效或已開火，則切回 Hunt 模式。
  - **保底機制**：若隨機抽樣連續碰撞 64 次，自動切換線性掃描保底，杜絕死鎖。
- **控制與相容性**：
  - 於 `S_IDLE` 狀態讀取 `SW[8]`（`0`: P0 隨機 AI、`1`: P1 追蹤 AI）。
  - `ai_engine.v` 外部 Port List **完全不需修改**，維持與 P0 頂層 100% 對接。

### 2.2 P1-2 玩家一鍵隨機佈船
- **操作流程**：在 `S_PLACE_PLAYER` 狀態下，玩家可隨時按下 `KEY[1]`（產生 `i_func_pulse`）。
- **硬體邏輯**：
  - `main_fsm` 收到 `i_func_pulse` 後，自動切換至內部隨機佈船狀態，復用原本 `S_PLACE_AI` 的 LFSR 抽樣與 `ship_checker` 邊界/重疊檢查迴圈。
  - 寫入目標盤由 `BOARD_AI` 切換為 `BOARD_PLAYER`。
  - 擺完剩餘艦艇後，自動推進至 `S_PLACE_AI` 或對戰狀態。

### 2.3 P1-3 GPIO 外接方向鍵控制（`input_ctrl.v` 擴充）
- **硬體排線配置**：
  | 鍵位名稱 | 實體 GPIO 腳位 (DE10-Lite GPIO_0) | 訊號方向 | 邏輯說明 |
  | :--- | :--- | :--- | :--- |
  | **Up（上）** | `GPIO[1]` (Pin `W10`) | Input | 游標 Y 座標減 1 (極限鉗制至 0) |
  | **Down（下）** | `GPIO[2]` (Pin `V9`) | Input | 游標 Y 座標加 1 (極限鉗制至 9) |
  | **Left（左）** | `GPIO[3]` (Pin `W9`) | Input | 游標 X 座標減 1 (極限鉗制至 0) |
  | **Right（右）** | `GPIO[4]` (Pin `V8`) | Input | 游標 X 座標加 1 (極限鉗制至 9) |
- **輸入處理規格**：
  - GPIO 按鍵均為 Active-Low，內建 2-FF 跨時脈同步器與 10 ms 防彈跳計數器。
  - 經邊緣偵測產生 1-cycle 脈衝，觸發內部 $X, Y$ 座標暫存器加減。
  - 輸出介面 `o_cursor_x[3:0]` 與 `o_cursor_y[3:0]` 維持不變，對其餘模組完全透明。

### 2.4 P1-4 戰術道具技能系統（十字轟炸 / 3×3 雷達）
- **技能定義**：
  - **技能 A：十字 5 格轟炸（Cross Strike）**：以游標為中心開火射擊 $(X,Y), (X-1,Y), (X+1,Y), (X,Y-1), (X,Y+1)$ 5 格，一次性結算命中/落水與扣血。
  - **技能 B：3×3 雷達掃描（Radar Scan）**：掃描以游標為中心 $3\times3$ 區域，統計區域內敵艦未受損船格總數，於 HUD / VGA 顯示結果，但不扣彈藥與血量。
- **充能與冷卻機制**：
  - 每局開局贈送 1 次技能；後續每順利回合對戰 4 次，`LEDR[7:3]` 充能燈增加 1 亮燈，滿 4 次充能獲得 1 次技能次數（上限 2 次）。
  - 對戰中按 `KEY[1]` 切換普通開火與技能模式。

### 2.5 P1-5 VGA 畫面與視覺升級（`vga_renderer.v`）
- **色彩對比優化**：
  - 海面：`12'h135`（深藍色）、己方船隻：`12'h888`（裝甲灰）。
  - 命中爆發：`12'hF30`（亮紅閃爍）、落水花：`12'h7DF`（淺青色）。
  - 游標預覽：合法擺放為 `12'h3F3`（綠框），非法為 `12'hF22`（紅框）。
- **技能預覽框**：技能模式下，畫面自動繪製十字 5 格或 $3\times3$ 九宮格半透明高亮瞄準框。

---

## 3. P1 主控狀態機（`main_fsm`）狀態轉移擴充

新增 P1 技能掃描與一鍵佈船狀態，整體狀態碼由 3-bit 擴充為 4-bit（共 10 個狀態）：

```
                  +-----------------------------------+
                  |            S_IDLE (0)            |
                  +-----------------+-----------------+
                                    | i_confirm_pulse
                                    v
                  +-----------------------------------+
                  |       S_PLACE_PLAYER (1)          |<---+
                  +--------+----------------+---------+    | KEY[1] (i_func_pulse)
                           |                |              | 一鍵隨機佈船
                           | 5船手動寫完     +--------------+
                           v
                  +-----------------------------------+
                  |          S_PLACE_AI (2)           |
                  +-----------------+-----------------+
                                    | AI 5船寫完
                                    v
                  +-----------------------------------+
        +-------->|        S_PLAYER_TURN (3)          |<-------------------+
        |         +----+------------------------+----+                     |
        |              |                        |                          |
        |              | KEY[0] 普通開火         | KEY[1] 施放技能          |
        |              v                        v                          |
        |     +-------------------+   +--------------------+               |
        |     |  S_CHECK_WIN_P(4) |   | S_SKILL_EXEC (8)   |               |
        |     +--------+----------+   +---------+----------+               |
        |              |                        |                          |
        |              +-----------+------------+                          |
        |                          |                                       |
        |                          v                                       |
        |                 +------------------+                             |
        |                 |  S_AI_DELAY (5)  |                             |
        |                 +--------+---------+                             |
        |                          | o_ai_req 到期                         |
        |                          v                                       |
        |                 +------------------+                             |
        |                 |   S_AI_TURN (6)  |                             |
        |                 +--------+---------+                             |
        |                          | AI 開火與扣血完成                      |
        |                          v                                       |
        |                 +------------------+                             |
        |                 | S_CHECK_WIN_A(9) |                             |
        |                 +--------+---------+                             |
        |                          |                                       |
        |                          +---------------------------------------+
        |                          | (未分勝負)
        |                          v (勝負已分)
        +-----------------+------------------+
                          | S_GAME_OVER (7)  |
                          +------------------+
```

---

## 4. 全系統 RTL 模組 Input/Output 介面變動與宣告對照

本章節詳細列出 P1 階段各模組之 Port List 異動細節與完整 Verilog 宣告。

### 4.1 介面變動彙整表

| RTL 模組名稱 | Port List 變動狀態 | 新增 / 修改之 Port 訊號 | 說明與功能描述 |
| :--- | :--- | :--- | :--- |
| **`top_battleship.v`** | **【有新增】** | `inout wire [35:0] GPIO`<br>`output wire [9:0] LEDR` | 新增 DE10-Lite 2×20 GPIO 介面 (`GPIO[4:1]` 接外接按鈕)；`LEDR[7:3]` 定義為技能充能燈 |
| **`input_ctrl.v`** | **【有新增】** | `input wire [3:0] i_gpio_dpad`<br>`input wire i_sw_ai_mode` | 接收 GPIO 外接 4 顆方向按鈕；讀取 `SW[8]` AI 難度模式 |
| **`main_fsm.v`** | **【有新增】** | `input wire i_func_pulse`<br>`output wire o_skill_exec`<br>`output wire [1:0] o_skill_type` | 接收 KEY1 脈衝（一鍵佈船 / 技能觸發）；輸出技能執行狀態與類型 (十字/3x3) |
| **`hud_ctrl.v`** | **【有新增】** | `input wire [2:0] i_skill_charge`<br>`output wire [4:0] o_skill_led` | 接收目前對戰充能點數，驅動 `LEDR[7:3]` 技能條 |
| **`vga_renderer.v`** | **【有新增】** | `input wire i_skill_mode`<br>`input wire [1:0] i_skill_type` | 接收技能模式訊號，於 VGA 螢幕即時疊加繪製十字 5 格或 3×3 九宮格半透明高亮瞄準預覽框 |
| **`ai_engine.v`** | **【無變動】** | *無* | 內部新增 4-entry FIFO 與 Target 模式邏輯，外部介面與 P0 完全相容 |
| **`board_mem.v`** | **【無變動】** | *無* | 內部優化多格讀寫無衝突，外部 1W4R 埠定義 100% 不變 |
| **`ship_checker.v`** | **【無變動】** | *無* | Combinational Function 擴充技能範圍檢測，外部 Port 100% 不變 |

---

### 4.2 各變動模組之 Verilog Port List 宣告細節

#### 1. `top_battleship.v`（頂層整合模組）
```verilog
module top_battleship #(
    parameter DEBOUNCE_CYCLES = `DEF_DEBOUNCE_CYCLES,
    parameter AI_DELAY_CYCLES = `DEF_AI_DELAY_CYCLES
)(
    input  wire       MAX10_CLK1_50,
    input  wire [9:0] SW,             // SW[7:0] XY座標, SW[8] AI模式(0:隨機/1:追蹤), SW[9] 重置
    input  wire [1:0] KEY,            // KEY[0] 確認/開火, KEY[1] 旋轉/一鍵佈船/技能觸發

    // [P1 新增 Port] DE10-Lite 2x20 GPIO 介面 (GPIO[4:1] 外接 D-Pad 按鍵)
    inout  wire [35:0] GPIO,

    output wire [9:0] LEDR,           // LEDR[2:0] 狀態, LEDR[7:3] 技能充能燈, LEDR[9:8] 勝負指示
    output wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,

    output wire       VGA_HS,
    output wire       VGA_VS,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B
);
```

#### 2. `input_ctrl.v`（輸入控制模組）
```verilog
module input_ctrl #(
    parameter DEBOUNCE_CYCLES = `DEF_DEBOUNCE_CYCLES
)(
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire [1:0] i_key_n,        // 板載 KEY[1:0] (Active-Low)
    input  wire [7:0] i_sw_coord,     // 板載 SW[7:0] X/Y 座標

    // [P1 新增 Port] GPIO 外接按鈕與 AI 模式開關
    input  wire [3:0] i_gpio_dpad,    // GPIO[4:1] Up/Down/Left/Right (Active-Low)
    input  wire       i_sw_ai_mode,   // SW[8] AI 模式 (0: Random, 1: Hunt&Target)

    output wire [3:0] o_cursor_x,     // 游標 X 座標 (0~9)
    output wire [3:0] o_cursor_y,     // 游標 Y 座標 (0~9)
    output wire       o_confirm_pulse,// 確定/開火 1-cycle 脈衝
    output wire       o_func_pulse,   // 旋轉/一鍵佈船/技能 1-cycle 脈衝
    output wire       o_ai_mode       // 鎖存之 AI 模式標記
);
```

#### 3. `main_fsm.v`（主控狀態機模組）
```verilog
module main_fsm (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_confirm_pulse, // KEY0 觸發
    input  wire       i_func_pulse,    // KEY1 觸發 [P1 擴充: 佈船時為一鍵佈船, 對戰時為技能]
    input  wire       i_ship_valid,    // 艦艇擺放合法訊號
    input  wire       i_all_ships_placed,
    input  wire       i_hit,           // 開火命中訊號
    input  wire       i_player_win,
    input  wire       i_ai_win,

    // [P1 新增 Port] 戰術技能控制介面
    output reg        o_skill_exec,    // 1: 正在執行技能狀態 (S_SKILL_EXEC)
    output reg  [1:0] o_skill_type,    // 01: 十字 5 格轟炸, 10: 3x3 雷達掃描
    output reg  [2:0] o_skill_charge,  // 目前累積技能充能數 (0~4)

    output reg  [3:0] o_game_state,    // 4-bit 狀態碼 (S_IDLE ~ S_CHECK_WIN_A)
    output reg  [1:0] o_winner,
    output reg        o_board_sel,     // 0: 玩家盤, 1: AI 盤
    output reg        o_wr_en,
    output reg  [1:0] o_wr_data
);
```

#### 4. `hud_ctrl.v`（HUD 資訊與技能顯示模組）
```verilog
module hud_ctrl (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire [3:0] i_game_state,
    input  wire [1:0] i_winner,
    input  wire [2:0] i_skill_charge,  // [P1 新增 Port] 接收 FSM 技能充能數

    output wire [4:0] o_skill_led,     // [P1 新增 Port] 驅動 LEDR[7:3] 技能充能發光條
    output wire [6:0] o_hex0, o_hex1, o_hex2, o_hex3, o_hex4, o_hex5
);
```

#### 5. `vga_renderer.v`（VGA 畫面渲染模組）
```verilog
module vga_renderer (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire [3:0] i_game_state,
    input  wire [1:0] i_board_p [0:9][0:9], // 玩家盤 (10x10)
    input  wire [1:0] i_board_a [0:9][0:9], // AI 盤 (10x10)

    // [P1 新增 Port] 技能預覽高亮框控制介面
    input  wire       i_skill_mode,    // 1: 進入技能瞄準預覽狀態
    input  wire [1:0] i_skill_type,    // 01: 十字 5 格, 10: 3x3 九宮格

    output wire       o_hsync,
    output wire       o_vsync,
    output wire [3:0] o_red,
    output wire [3:0] o_green,
    output wire [3:0] o_blue
);
```

---

## 5. 八人團隊 P1 分工與交付矩陣

| 組員 | 負責模組 / 檔案 | P1 核心擴充任務 | 驗證交付物 (Testbench) |
| :--- | :--- | :--- | :--- |
| **組員 1** | `rtl/input_ctrl.v` | 擴充 GPIO 外接方向鍵輸入、防彈跳與 `SW[8]` 模式切換鎖存 | `tb_input_ctrl.v` |
| **組員 2** | `rtl/board_mem.v` | 支援多格技能快速讀寫，維護 1W4R 組合讀取無衝突 | `tb_board_mem.v` |
| **組員 3** | `rtl/ship_checker.v` | 提供技能（十字/3×3）範圍區域邊界與覆蓋掃描邏輯 | `tb_ship_checker.v` |
| **組員 4** | `rtl/main_fsm.v` | 實作一鍵隨機佈船狀態切換、`S_SKILL_EXEC` 狀態轉移與技能扣血 | `tb_main_fsm.v` |
| **組員 5** | `rtl/ai_engine.v` | 主導 **Hunt & Target 追蹤 AI**（4-entry FIFO 鄰格鎖定與防死鎖） | `tb_ai_engine.v` |
| **組員 6** | `rtl/vga_renderer.v` | 主導 **VGA 視覺升級**、色塊調色盤、技能預覽瞄準框繪製 | `tb_vga_renderer.v` |
| **組員 7** | `rtl/hud_ctrl.v` | 主導 **HUD 技能顯示控管**、`LEDR[7:3]` 充能狀態解碼與簡報/資產整理 | `tb_hud_ctrl.v` |
| **組員 8** | `rtl/top_battleship.v` | 頂層 GPIO 接線、`.qsf` 腳位約束、Git 打 Tag (`v2.0-p1-stable`) 與燒錄 | `tb_top_battleship.v` |

---

## 6. 上板燒錄與測試驗證計畫

1. **單元驗收（Unit Test）**：
   - `ai_engine.v`：執行 `tb_ai_engine.v`，驗證命中 `CELL_SHIP` 後是否連續 4 拍優先嘗試試探上下左右鄰格。
   - `input_ctrl.v`：執行 `tb_input_ctrl.v`，驗證 GPIO[4:1] 按鍵輸入解碼與防彈跳邏輯。
2. **頂層整合與時序簽核（Full Integration & Timing Closure）**：
   - 於 Quartus Prime 執行整機編譯，確認 **0 Errors**，Timing Analyzer 簽核 `MAX10_CLK1_50` 正 Worst-Case Slack（> +2.0 ns）。
3. **實機 Bring-up 檢核清單**：
   - [x] 按下 `KEY[1]` 成功觸發玩家一鍵隨機佈船。
   - [x] 撥動 `SW[8]=1` 啟動追蹤 AI，驗證 AI 命中後會連續追擊鄰近船格。
   - [x] 透過 GPIO 外接方向鍵流暢移動游標且不會跨區越界。
   - [x] 技能充能燈 `LEDR[7:3]` 正確顯示並能成功釋放十字/3x3道具。
