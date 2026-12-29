# DE10-Lite FPGA 海戰棋 (Battleship) P1 增量系統規格書

## 1. P1 系統總覽與擴充目標

本規格書（`docs/spec_p1.md`）基於已通過上板驗證之 P0 核心海戰棋系統，定義 P1 階段之功能擴充、介面變動、狀態機增量與 8 人分工規劃。

P1 開發原則為：**以 P0 的 RTL 為基礎只增不刪，極小化主控狀態機（`main_fsm`）改動，`board_mem` 與 `ship_checker` 完全不動**。本文件未提到的 P0 訊號、行為與時序，一律維持 `docs/spec_p0.md` 的定義。

### 1.1 P1 延伸功能組合（5 大升級重點）
1. **P1-1 智慧追蹤 AI（Hunt & Target AI）**：AI 於隨機開火擊中船隻後切換為追擊模式，優先試探命中格的上下左右鄰格。
2. **P1-2 一鍵隨機佈船（One-Key Auto Placement）**：佈船階段允許玩家按 `KEY[1]`，復用現有 AI 隨機佈船邏輯，數微秒內完成剩餘艦艇佈陣。
3. **P1-3 GPIO 外接方向鍵控制（External D-Pad）**：2×20 GPIO 外接 4 顆微動按鈕，提升游標移動操控手感，`input_ctrl.v` 內建防彈跳與同步。
4. **P1-4 戰術道具技能系統（Tactical Skill System）**：對戰階段支援充能制「十字 5 格轟炸」與「3×3 雷達掃描」，`LEDR[7:3]` 即時顯示技能次數與充能進度。
5. **P1-5 畫面與視覺升級（VGA Visual Enhancements）**：12-bit RGB 復古海戰配色優化、技能範圍預覽框繪製。

### 1.2 P1 操作配置總表

| 遊戲狀態 | `KEY[0]` | `KEY[1]` | `SW[8]` |
| :--- | :--- | :--- | :--- |
| `S_IDLE` | 開始遊戲，**同時鎖存 AI 模式** | 無作用 | AI 模式（`0` 隨機、`1` 追蹤） |
| `S_PLACE_PLAYER` | 擺放目前艦艇 | 一鍵隨機佈置剩餘艦艇 | 擺船方向（同 P0） |
| `S_PLAYER_TURN` | 以目前瞄準模式執行 | 切換瞄準模式：普通 → 十字 → 雷達 → 普通 | 無作用 |
| `S_GAME_OVER` | 回到 `S_IDLE` | 回到 `S_IDLE` | 無作用 |

- 旋轉船隻只用 `SW[8]`，`KEY[1]` 不負責旋轉。
- 同一時脈同時收到 `KEY[0]` 與 `KEY[1]` 脈衝時，以 `KEY[0]` 優先。

---

## 2. 核心功能規格與硬體邏輯細節

### 2.1 P1-1 Hunt & Target 追蹤 AI（`ai_engine.v`）
- **運作機制**：
  - **Hunt 模式（隨機搜尋）**：沿用 P0 行為，利用 8-bit LFSR 產生座標，並經 `board_mem` 讀取埠 3 檢查玩家盤是否為未開火格（`CELL_EMPTY` 或 `CELL_SHIP`）。
  - **命中判定**：`ai_engine` 接受某格為目標的當拍，若 `i_rd_ai_data == CELL_SHIP`，該發必定命中，不需 `main_fsm` 回傳結果。此資訊**只能用於命中後推入鄰格**，不可用來挑選目標，否則等同 AI 作弊。
  - **推入鄰格**：命中後進入 `ST_PUSH`，以 4 拍依序將上、下、左、右鄰格推入 FIFO；超出 `0~9` 的鄰格不推入。
  - **Target 模式（重點追擊）**：收到 `i_ai_req` 時若 FIFO 非空，每拍取出一格檢查；未開火則採用，已開火則丟棄並取下一格。FIFO 取空仍無合法格時，切回 Hunt 模式。
  - **保底機制**：Hunt 隨機抽樣連續碰撞 64 次，自動切換線性掃描保底（同 P0）。
- **FIFO 深度**：**64 筆 × 8 bits（`{y, x}`）**。追擊中會連續命中，4 筆不足。每局第 17 次命中即結束，因此最多只有 16 次命中需要推入，16 × 4 = 64 筆，**不會溢位**，也不需要滿載判斷。讀寫指標用 7 bits。
- **停止條件**：硬體不記錄各艦艇身分，AI 無法得知是否擊沉。追擊持續到 FIFO 取空為止。
- **模式與清除**：
  - `i_ai_mode = 0` 時不推入 FIFO，行為與 P0 完全相同。
  - `i_clear_all` 為 `1` 時清空 FIFO，避免上一局殘留目標帶入新局。
- **時序限制**：`AI_DELAY_CYCLES` 不得小於 `8`，確保下一次 `i_ai_req` 前 `ST_PUSH` 已完成（Testbench 用的 `10` 可行）。

### 2.2 P1-2 玩家一鍵隨機佈船（`main_fsm.v`）
- **操作流程**：在 `S_PLACE_PLAYER` 狀態下，玩家可隨時按下 `KEY[1]`（產生 `i_func_pulse`）。已手動擺好的船保留，只隨機擺放從 `o_cur_ship_idx` 起的剩餘艦艇。
- **硬體邏輯**：
  - **不新增狀態碼**。以內部旗標 `r_auto_place` 記錄，`o_game_state` 維持 `S_PLACE_PLAYER`。
  - 收到 `i_func_pulse` 時不論位於哪個 `r_phase` 都要記下旗標，不可漏接；待目前的檢查或寫入完成後才開始抽樣。
  - 開始抽樣前必須先將 `o_place_valid` 清為 `0`，否則會把目前游標位置誤當成抽樣結果直接寫入。
  - 抽樣、`ship_checker` 檢查與逐格寫入流程與 `S_PLACE_AI` 相同，但檢查盤與寫入盤為 `BOARD_PLAYER`。
  - 第 5 艘寫完後清除 `r_auto_place`、`o_cur_ship_idx` 歸零，進入 `S_PLACE_AI`。

### 2.3 P1-3 GPIO 外接方向鍵控制（`input_ctrl.v` 擴充）
- **硬體排線配置**：
  | 鍵位名稱 | 頂層訊號 | FPGA 腳位 | 2×20 排針腳號 | 邏輯說明 |
  | :--- | :--- | :--- | :--- | :--- |
  | **Up（上）** | `GPIO[1]` | `W10` | 2 | 游標 Y 座標減 1（到 0 為止） |
  | **Down（下）** | `GPIO[2]` | `V9` | 3 | 游標 Y 座標加 1（到 9 為止） |
  | **Left（左）** | `GPIO[3]` | `W9` | 4 | 游標 X 座標減 1（到 0 為止） |
  | **Right（右）** | `GPIO[4]` | `V8` | 5 | 游標 X 座標加 1（到 9 為止） |
- **接線**：每顆按鈕一端接上表排針、另一端接 **GND（排針 12 或 30）**。**禁止接到排針 11（5V）**，I/O 為 3.3V。
- **上拉**：按鍵為 Active-Low，必須在 `.qsf` 開啟 FPGA 內部弱上拉（見 4.3）。未開啟時放開按鍵的腳位會浮接，造成游標亂跳。
- **輸入處理規格**：
  - 4 顆按鍵各自經 2-FF 同步器與 10 ms 防彈跳（`DEBOUNCE_CYCLES`），再經負緣偵測產生 1-cycle 脈衝。
  - 每按一次移動一格，長按不連發。
- **與 `SW[7:0]` 並存規則**：游標改為單一座標暫存器，每拍依下列優先序更新：
  1. 重置時座標與「前一拍 `SW[7:0]`」暫存器皆為 `0`。
  2. 同步後的 `SW[7:0]` 與前一拍不同：載入撥碼開關值（超過 `9` 鉗制為 `9`）。
  3. 否則依方向鍵脈衝加減 1。同時按上下或左右時，該軸不動。
  - 不碰方向鍵時，操作結果與 P0 相同。用過方向鍵後再撥任一 `SW[7:0]`，游標會跳到撥碼開關指定位置，屬正常行為。
  - 輸出介面 `o_cursor_x[3:0]` 與 `o_cursor_y[3:0]` 維持不變，對其餘模組完全透明。

### 2.4 P1-4 戰術道具技能系統（十字轟炸 / 3×3 雷達）
- **瞄準模式編碼 `o_skill_type`**（新增於 `battleship_defs.vh`）：

  | 編碼 | 巨集名稱 | 說明 |
  | :--- | :--- | :--- |
  | `2'b00` | `SKILL_NONE` | 普通開火 |
  | `2'b01` | `SKILL_CROSS` | 十字 5 格轟炸 |
  | `2'b10` | `SKILL_RADAR` | 3×3 雷達掃描 |

- **模式切換**：在 `S_PLAYER_TURN` 按 `KEY[1]` 依「普通 → 十字 → 雷達 → 普通」循環。技能次數為 `0` 時維持普通開火。技能執行後自動回到普通開火。
- **共同執行規則**：
  - 按 `KEY[0]` 時鎖存游標為中心座標，進入 `S_SKILL_EXEC`。
  - `board_mem` 每拍只能寫一格，因此**逐格處理**：每格 2 拍（先送讀取位址，再判讀並寫入），十字 5 格、雷達 9 格。
  - 座標大於 `9` 的格子一律跳過。4-bit 運算 `0 - 1 = 15`，因此同一個 `> 9` 判斷即可涵蓋四個邊。
- **技能 A：十字 5 格轟炸（Cross Strike）**：
  - 範圍為 $(X,Y), (X-1,Y), (X+1,Y), (X,Y-1), (X,Y+1)$。
  - 每格規則同普通開火：`EMPTY` 寫 `MISS`；`SHIP` 寫 `HIT` 且 `ai_hp - 1`；`MISS/HIT` 跳過。
  - 若 5 格全部無效（越界或已開火），不扣技能次數、不換回合，回到 `S_PLAYER_TURN`。
- **技能 B：3×3 雷達掃描（Radar Scan）**：
  - 統計範圍內敵方 `CELL_SHIP`（未受損船格）總數，不寫入棋盤、不扣血，但**消耗 1 次技能並換 AI 回合**。
  - 結果由 `o_radar_count`（`0~9`）與 `o_radar_valid` 輸出，顯示於七段顯示器：`HEX5` 顯示 `r`、`HEX4` 顯示數量。
  - `o_radar_valid` 維持到玩家下一次在 `S_PLAYER_TURN` 按 `KEY[0]` 或 `KEY[1]`，或回到 `S_IDLE` 為止，之後 `HEX5/HEX4` 恢復顯示座標。
- **充能機制**：
  - 每局於 `S_IDLE` 初始化：技能次數 `o_skill_stock = 1`、充能 `o_skill_charge = 0`、瞄準模式 `SKILL_NONE`。
  - 每完成 1 次有效的普通開火（不論命中與否），充能加 1；重複開火與施放技能不充能。
  - 充能滿 4 次時，技能次數加 1、充能歸零，因此 `o_skill_charge` 只會是 `0~3`。
  - 技能次數上限 2。已達上限時充能停在 `0`，不累積。
- **`LEDR[7:3]` 顯示**：

  | LED | 內容 | 亮燈規則 |
  | :--- | :--- | :--- |
  | `LEDR[4:3]` | 技能次數 | 0 次 `00`、1 次 `01`、2 次 `11` |
  | `LEDR[7:5]` | 充能進度 | 0 次 `000`、1 次 `001`、2 次 `011`、3 次 `111` |

### 2.5 P1-5 VGA 畫面與視覺升級（`vga_renderer.v`）
- **色彩對比優化**：
  - 海面：`12'h135`（深藍色）、己方船隻：`12'h888`（裝甲灰）。
  - 命中爆發：`12'hF30`（亮紅閃爍）、落水花：`12'h7DF`（淺青色）。閃爍以模組內部的畫面計數器產生，不需新增接腳。
  - 佈船預覽：合法擺放為 `12'h3F3`（綠），非法為 `12'hF22`（紅）。
- **技能預覽框**：`S_PLAYER_TURN` 且 `i_skill_type` 非 `SKILL_NONE` 時，於敵方盤標示十字 5 格或 3×3 九宮格，超出棋盤的部分不繪製。
  - 「半透明」以混色實作：將該格原色與高亮色各取一半相加，不需要額外記憶體。
  - 混色必須使用**遮罩後**的格子狀態（P0 的 `r_cell`）。若直接使用 `i_rd_vga_data`，未擊中的敵艦會在預覽框內露出。

---

## 3. P1 主控狀態機（`main_fsm`）狀態轉移擴充

新增技能執行（`8`）與 AI 勝負判定（`9`）兩個狀態，狀態碼由 3-bit 擴充為 **4-bit**，共 10 個狀態。`0~7` 的編號與 P0 相同。

| 狀態碼 | 名稱 | P1 行為（未列出者同 P0） | 轉移條件 → 下一狀態 |
| :--- | :--- | :--- | :--- |
| `4'd0` | `S_IDLE` | 另初始化技能次數、充能、瞄準模式與雷達結果 | `i_confirm_pulse` → 鎖存 `i_orient` 至 `o_ai_mode`，進 `S_PLACE_PLAYER` |
| `4'd1` | `S_PLACE_PLAYER` | `i_func_pulse` 啟動一鍵隨機佈船（留在本狀態） | 5 艘寫完 → `S_PLACE_AI` |
| `4'd2` | `S_PLACE_AI` | 同 P0 | 5 艘寫完 → `S_PLAYER_TURN` |
| `4'd3` | `S_PLAYER_TURN` | `i_func_pulse` 切換瞄準模式 | 普通開火有效 → `S_CHECK_WIN_P`；技能模式按 `KEY[0]` → `S_SKILL_EXEC` |
| `4'd4` | `S_CHECK_WIN_P` | 同 P0（普通開火與技能共用） | `ai_hp == 0` → `S_GAME_OVER`；否則 → `S_AI_DELAY` |
| `4'd5` | `S_AI_DELAY` | 同 P0 | 計數完成並送出 `o_ai_req` → `S_AI_TURN` |
| `4'd6` | `S_AI_TURN` | 更新玩家盤並扣血；勝負判定移至 `S_CHECK_WIN_A` | 寫入完成 → `S_CHECK_WIN_A` |
| `4'd7` | `S_GAME_OVER` | 同 P0 | `i_confirm_pulse` 或 `i_func_pulse` → `S_IDLE` |
| `4'd8` | `S_SKILL_EXEC` | 逐格執行十字轟炸或雷達掃描 | 完成 → `S_CHECK_WIN_P`；十字 5 格全部無效 → `S_PLAYER_TURN` |
| `4'd9` | `S_CHECK_WIN_A` | 檢查 `player_hp == 0` | 歸零（`winner = WIN_AI`）→ `S_GAME_OVER`；否則 → `S_PLAYER_TURN` |

```
 S_IDLE(0) --KEY[0]--> S_PLACE_PLAYER(1) --5 船寫完--> S_PLACE_AI(2)
    ^                    KEY[1]: 一鍵隨機佈船                |
    |                                                        | AI 5 船寫完
    |                                                        v
    |        +--------------------------------------> S_PLAYER_TURN(3) <---------+
    |        |                                          |          |             |
    |        | 十字 5 格全部無效            普通開火有效 |          | 技能模式     |
    |        |                                          |          | + KEY[0]    |
    |        |                                          |          v             |
    |        +------------------------------------------|--- S_SKILL_EXEC(8)     |
    |                                                   |          |             |
    |                                                   v          | 執行完成    |
    |                         ai_hp == 0        S_CHECK_WIN_P(4) <-+             |
    |                     +---------------------------- |                        |
    |                     |                             | 未分勝負               |
    |                     |                             v                        |
    |                     |                       S_AI_DELAY(5)                  |
    |                     |                             | o_ai_req               |
    |                     |                             v                        |
    |                     |                       S_AI_TURN(6)                   |
    |                     |                             | 寫入完成               |
    |                     v      player_hp == 0         v          未分勝負      |
    +--KEY[0]/KEY[1]-- S_GAME_OVER(7) <--------- S_CHECK_WIN_A(9) ---------------+
```

- `battleship_defs.vh` 的 `S_*` 巨集須全部改為 `4'd` 常數；`main_fsm`、`vga_renderer`、`hud_ctrl` 的狀態接腳與 `top_battleship` 的 `w_game_state` 須**同時**改為 4 bits，漏改任一處會截斷成 3 bits。
- `LEDR[2:0]` 只顯示狀態碼低 3 bits，狀態 `8`、`9` 會短暫顯示為 `0`、`1`。兩者僅停留數個時脈，肉眼看不到，但 Testbench 不可只靠 `LEDR[2:0]` 判斷這兩個狀態。

---

## 4. 全系統 RTL 模組 Input/Output 介面變動與宣告對照

> 以下宣告以 P0 現行 RTL 為基礎，標示 `[P1 新增]` 或 `[P1 修改]` 者才是變動，其餘接腳一律保留。

### 4.1 介面變動彙整表

| RTL 模組名稱 | Port List 變動狀態 | 新增 / 修改之 Port 訊號 | 說明與功能描述 |
| :--- | :--- | :--- | :--- |
| **`top_battleship.v`** | **【有新增】** | `input wire [4:1] GPIO` | 只宣告實際使用的 4 支腳。若宣告 `[35:0]`，其餘未指定位置的腳會被 Quartus 自動分配 |
| **`input_ctrl.v`** | **【有新增】** | `input wire [3:0] i_dpad_n` | 外接方向鍵（Active-Low）。AI 模式沿用 `o_orient`，不需另開接腳 |
| **`main_fsm.v`** | **【有新增／修改】** | 修改：`o_game_state` 改 4 bits<br>新增：`o_ai_mode`、`o_skill_type[1:0]`、`o_skill_stock[1:0]`、`o_skill_charge[1:0]`、`o_radar_valid`、`o_radar_count[3:0]` | `i_func_pulse` 於 P0 已存在 |
| **`ai_engine.v`** | **【有新增】** | `input wire i_clear_all`<br>`input wire i_ai_mode` | 新局清空 FIFO；選擇隨機或追蹤模式 |
| **`hud_ctrl.v`** | **【有新增／修改】** | 修改：`i_game_state` 改 4 bits<br>新增：`i_skill_stock[1:0]`、`i_skill_charge[1:0]`、`i_radar_valid`、`i_radar_count[3:0]` | `LEDR[7:3]` 由既有的 `o_ledr[7:3]` 輸出，不另開接腳以免重複驅動 |
| **`vga_renderer.v`** | **【有新增／修改】** | 修改：`i_game_state` 改 4 bits<br>新增：`i_skill_type[1:0]` | `SKILL_NONE` 即代表非技能模式。棋盤仍由讀取埠 4 逐格查詢 |
| **`board_mem.v`** | **【無變動】** | *無* | 技能由 `main_fsm` 逐格讀寫，沿用 1W4R |
| **`ship_checker.v`** | **【無變動】** | *無* | 技能邊界由 `main_fsm` 判斷，本模組只負責佈船檢查 |

### 4.2 各變動模組之 Verilog Port List 宣告細節

#### 1. `top_battleship.v`（頂層整合模組）
```verilog
module top_battleship #(
    parameter DEBOUNCE_CYCLES = `DEF_DEBOUNCE_CYCLES,
    parameter AI_DELAY_CYCLES = `DEF_AI_DELAY_CYCLES
)(
    input  wire       MAX10_CLK1_50,
    input  wire [9:0] SW,
    input  wire [1:0] KEY,
    input  wire [4:1] GPIO,           // [P1 新增] 外接方向鍵 (Active-Low)

    output wire [9:0] LEDR,
    output wire [6:0] HEX0,
    output wire [6:0] HEX1,
    output wire [6:0] HEX2,
    output wire [6:0] HEX3,
    output wire [6:0] HEX4,
    output wire [6:0] HEX5,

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
    input  wire [9:0] i_sw,
    input  wire [1:0] i_key_n,
    input  wire [3:0] i_dpad_n,        // [P1 新增] {Right, Left, Down, Up}，接 GPIO[4:1]

    output wire       o_rst_n,         // [P1 修改] 改 wire 並以 assign 驅動，見下方說明
    output reg  [3:0] o_cursor_x,
    output reg  [3:0] o_cursor_y,
    output reg        o_orient,
    output reg        o_confirm_pulse,
    output reg        o_func_pulse
);
```
- `o_rst_n` 由本模組產生，因此沒有 `i_rst_n` 輸入。
- P0 以 `always @(*)` 驅動 `o_rst_n`，在 Icarus Verilog 中時間 0 不會觸發，重置訊號會維持未知值。改用連續指定（`assign`）後，各模擬器行為一致。

#### 3. `main_fsm.v`（主控狀態機模組）
```verilog
module main_fsm #(
    parameter AI_DELAY_CYCLES = `DEF_AI_DELAY_CYCLES
)(
    input  wire       i_clk,
    input  wire       i_rst_n,

    // From input_ctrl
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire       i_orient,        // S_IDLE 時代表 AI 模式，佈船時代表方向
    input  wire       i_confirm_pulse,
    input  wire       i_func_pulse,

    // From board_mem Read Port 1
    input  wire [1:0] i_rd_fsm_data,

    // From ship_checker
    input  wire       i_chk_done,
    input  wire       i_chk_valid,

    // From ai_engine
    input  wire       i_ai_valid,
    input  wire [3:0] i_ai_target_x,
    input  wire [3:0] i_ai_target_y,
    input  wire [7:0] i_rand_val,

    // Status Outputs
    output reg  [3:0] o_game_state,    // [P1 修改] 3 -> 4 bits
    output reg  [1:0] o_winner,
    output reg  [2:0] o_cur_ship_idx,
    output reg        o_place_valid,
    output reg  [4:0] o_player_hp,
    output reg  [4:0] o_ai_hp,

    // [P1 新增] 技能與 AI 模式
    output reg        o_ai_mode,       // 0: 隨機, 1: 追蹤（離開 S_IDLE 時鎖存）
    output reg  [1:0] o_skill_type,    // SKILL_NONE / SKILL_CROSS / SKILL_RADAR
    output reg  [1:0] o_skill_stock,   // 可用技能次數 0~2
    output reg  [1:0] o_skill_charge,  // 充能進度 0~3
    output reg        o_radar_valid,
    output reg  [3:0] o_radar_count,   // 0~9

    // Board Write & Read Control
    output reg        o_clear_all,
    output reg        o_wr_en,
    output reg        o_wr_board_sel,
    output reg  [3:0] o_wr_x,
    output reg  [3:0] o_wr_y,
    output reg  [1:0] o_wr_data,
    output reg        o_rd_fsm_board_sel,
    output reg  [3:0] o_rd_fsm_x,
    output reg  [3:0] o_rd_fsm_y,

    // Checker Control
    output reg        o_chk_start,
    output reg        o_chk_board_sel,
    output reg  [3:0] o_chk_x,
    output reg  [3:0] o_chk_y,
    output reg        o_chk_orient,
    output reg  [2:0] o_chk_ship_idx,

    // AI Control
    output reg        o_ai_req
);
```

#### 4. `ai_engine.v`（AI 決策模組）
```verilog
module ai_engine (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_clear_all,     // [P1 新增] 接 main_fsm 的 o_clear_all，清空 FIFO
    input  wire       i_ai_mode,       // [P1 新增] 0: 隨機, 1: 追蹤
    input  wire       i_ai_req,
    input  wire [1:0] i_rd_ai_data,
    output reg  [3:0] o_rd_ai_x,
    output reg  [3:0] o_rd_ai_y,
    output reg  [3:0] o_ai_target_x,
    output reg  [3:0] o_ai_target_y,
    output reg        o_ai_valid,
    output wire [7:0] o_rand_val
);
```

#### 5. `hud_ctrl.v`（HUD 資訊與技能顯示模組）
```verilog
module hud_ctrl (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire [3:0] i_game_state,    // [P1 修改] 3 -> 4 bits
    input  wire [1:0] i_winner,
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire [4:0] i_player_hp,
    input  wire [4:0] i_ai_hp,
    input  wire [1:0] i_skill_stock,   // [P1 新增]
    input  wire [1:0] i_skill_charge,  // [P1 新增]
    input  wire       i_radar_valid,   // [P1 新增]
    input  wire [3:0] i_radar_count,   // [P1 新增]

    output wire [6:0] o_hex5,          // i_radar_valid 時顯示 r (7'b0101111)
    output wire [6:0] o_hex4,          // i_radar_valid 時顯示 i_radar_count
    output wire [6:0] o_hex3,
    output wire [6:0] o_hex2,
    output wire [6:0] o_hex1,
    output wire [6:0] o_hex0,
    output reg  [9:0] o_ledr           // [9:8] 勝負, [7:3] 技能, [2:0] 狀態碼低 3 bits
);
```

#### 6. `vga_renderer.v`（VGA 畫面渲染模組）
```verilog
module vga_renderer (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_pixel_tick,

    input  wire [3:0] i_game_state,    // [P1 修改] 3 -> 4 bits
    input  wire [1:0] i_winner,
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire       i_orient,
    input  wire [2:0] i_cur_ship_idx,
    input  wire       i_place_valid,
    input  wire [1:0] i_skill_type,    // [P1 新增] 技能預覽範圍

    input  wire [1:0] i_rd_vga_data,
    output reg        o_rd_vga_board_sel,
    output reg  [3:0] o_rd_vga_x,
    output reg  [3:0] o_rd_vga_y,

    output reg        o_vga_hsync,
    output reg        o_vga_vsync,
    output reg  [3:0] o_vga_r,
    output reg  [3:0] o_vga_g,
    output reg  [3:0] o_vga_b
);
```

### 4.3 腳位與時序約束

`GPIO` 腳位須加入 **`quartus/battleship.qsf`**，這是 Quartus 實際編譯使用的檔案。`constraints/de10_lite_pins.qsf` 沒有被專案引用，請同步更新以保持一致，但只改它不會生效。

```tcl
set_location_assignment PIN_W10 -to GPIO[1]
set_location_assignment PIN_V9  -to GPIO[2]
set_location_assignment PIN_W9  -to GPIO[3]
set_location_assignment PIN_V8  -to GPIO[4]
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to GPIO[*]
set_instance_assignment -name WEAK_PULL_UP_RESISTOR ON -to GPIO[*]
```

`constraints/timing.sdc` 的輸入 false path 須加入 `GPIO`：

```tcl
set_false_path -from [get_ports {SW[*] KEY[*] GPIO[*]}] -to *
```

---

## 5. 八人團隊 P1 分工與交付矩陣

| 組員 | 負責模組 / 檔案 | P1 核心擴充任務 | 驗證交付物 (Testbench) |
| :--- | :--- | :--- | :--- |
| **組員 1** | `rtl/input_ctrl.v` | 擴充 GPIO 外接方向鍵、防彈跳、與 `SW[7:0]` 並存規則，`o_rst_n` 改用 `assign` | `tb_input_ctrl.v` |
| **組員 2** | `rtl/board_mem.v` | RTL 不變；確認逐格技能讀寫不需修改本模組 | `tb_board_mem.v`（回歸測試） |
| **組員 3** | `rtl/ship_checker.v` | RTL 不變；確認一鍵佈船對 `BOARD_PLAYER` 的檢查正確 | `tb_ship_checker.v`（回歸測試） |
| **組員 4** | `rtl/main_fsm.v` | 實作一鍵隨機佈船、AI 模式鎖存、技能模式切換與充能、`S_SKILL_EXEC`、`S_CHECK_WIN_A` | `tb_main_fsm.v` |
| **組員 5** | `rtl/ai_engine.v` | 主導 **Hunt & Target 追蹤 AI**（64 筆 FIFO 鄰格追擊、新局清空） | `tb_ai_engine.v` |
| **組員 6** | `rtl/vga_renderer.v` | 主導 **VGA 視覺升級**、色塊調色盤、技能預覽瞄準框繪製 | `tb_vga_renderer.v` |
| **組員 7** | `rtl/hud_ctrl.v` | 主導 **HUD 技能顯示控管**、`LEDR[7:3]` 解碼、雷達結果顯示與簡報/資產整理 | `tb_hud_ctrl.v` |
| **組員 8** | `rtl/top_battleship.v`、`rtl/battleship_defs.vh`、`quartus/`、`constraints/` | 頂層接線、4-bit 狀態碼與 `SKILL_*` 巨集、腳位與時序約束、Git 打 Tag (`v2.0-p1-stable`) 與燒錄 | `tb_top_battleship.v` |

組員 8 應**最先**合併 `battleship_defs.vh` 與各模組的新接腳宣告，其他人再實作內部邏輯，避免整合時接腳不一致。

---

## 6. 上板燒錄與測試驗證計畫

1. **既有 Testbench 必要更新**：
   - `tb_main_fsm.v`、`tb_hud_ctrl.v`、`tb_vga_renderer.v`：狀態訊號改為 4 bits，並接上新增接腳。
   - `tb_ai_engine.v`：接上 `i_clear_all`、`i_ai_mode`；`tb_input_ctrl.v`：`i_dpad_n` 預設 `4'b1111`；`tb_top_battleship.v`：`GPIO` 預設 `4'b1111`。
   - `tb_hud_ctrl.v`：原本預期 `LEDR[7:3]` 恆為 `0`，須改為 2.4 節的顯示規則。
   - `tb_vga_renderer.v`：預期顏色須改為 2.5 節的新配色。
2. **單元驗收（Unit Test）**：
   - `ai_engine.v`：追蹤模式命中後，接下來的 AI 回合優先試探合法的上下左右鄰格；連續 100 發不重複；線性掃描保底可觸發；`i_clear_all` 後 FIFO 為空；`i_ai_mode = 0` 時行為同 P0。
   - `input_ctrl.v`：四個方向各移動一格、邊界停住、短彈跳不觸發、撥動 `SW[7:0]` 後載入新座標。
   - `main_fsm.v`：手動擺 0、2、4 艘後一鍵佈船皆得到 17 格；十字轟炸於四個角落與已開火格的處理；雷達不改變棋盤；充能與次數上限；以十字轟炸擊沉最後一格可獲勝。
   - `hud_ctrl.v`：各種技能次數與充能組合的 `LEDR[7:3]`；雷達結果顯示與恢復座標。
   - `vga_renderer.v`：十字與 3×3 預覽範圍與邊界裁切；預覽框內未擊中的敵艦不露出。
3. **頂層整合與時序簽核（Full Integration & Timing Closure）**：
   - 於 Quartus Prime 執行整機編譯，確認 **0 Errors**，Timing Analyzer 簽核 `MAX10_CLK1_50` 正 Worst-Case Slack（> +2.0 ns）。
   - 檢查 Fitter 報告：`GPIO[4:1]` 位於 `W10 / V9 / W9 / V8` 且弱上拉已開啟。
4. **實機 Bring-up 檢核清單**（實測通過後才打勾）：
   - [ ] 按下 `KEY[1]` 成功觸發玩家一鍵隨機佈船。
   - [ ] 於 `S_IDLE` 撥 `SW[8]=1` 後開始遊戲，AI 命中後會追擊鄰近船格。
   - [ ] 透過 GPIO 外接方向鍵流暢移動游標且不會越界，放開時游標不會亂跳。
   - [ ] `LEDR[7:3]` 正確顯示技能次數與充能，並能成功施放十字轟炸與 3×3 雷達。
   - [ ] 雷達結果正確顯示於 `HEX5/HEX4`，技能預覽框不洩漏敵艦位置。
   - [ ] 連續重開 5 局，每局技能次數、充能與 AI 追擊狀態皆正確重置。
