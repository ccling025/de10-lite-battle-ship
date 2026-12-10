# DE10-Lite FPGA Battleship P0 核心系統規格書

- **遊戲模式**：標準 10×10 雙棋盤、單人對戰 AI

---

## 1. 全域時脈、重置與命名規範

1. **單一時脈域**：全系統所有正反器統一使用板載 50 MHz `i_clk`（`MAX10_CLK1_50`）。
2. **VGA 像素致能**：由 `top_battleship` 透過 1-bit 除頻器產生 25 MHz `i_pixel_tick`（每 2 個時脈拉高 1 週期），不另開第二條時脈域。
3. **同步低電位重置**：全域重置訊號 `i_rst_n`（`0` 重置、`1` 正常）由 `input_ctrl` 將板載 **`SW[9]`（向上撥 `1` 為重置）** 經反相與兩級同步器產生。
4. **標準時序寫法**：
   ```verilog
   always @(posedge i_clk) begin
       if (!i_rst_n) begin
           // 初始化暫存器
       end else begin
           // 正常狀態更新
       end
   end
   ```
5. **命名與觸發規則**：`i_` 輸入、`o_` 輸出、`r_` 內部暫存器、`w_` 內部線網。所有觸發事件一律為 **1-cycle 正緣脈衝（Pulse）**，其餘狀態與資料維持**持續電位（Level）**。

---

## 2. 實體操作介面與編碼定義

### DE10-Lite 控制配置
- `SW[3:0]`：游標 X 座標（`0~9`，輸入 `10~15` 自動鉗制於 `9`）
- `SW[7:4]`：游標 Y 座標（`0~9`，輸入 `10~15` 自動鉗制於 `9`）
- `SW[8]`：擺船方向（`0` 水平向右、`1` 垂直向下）
- `SW[9]`：全域硬體重置（`1` 觸發重置、`0` 正常運行）
- `KEY[0]`：確認開始／擺放船艦／開火（Active-Low）
- `KEY[1]`：功能鍵／結束後重新開局（Active-Low）

### 棋盤單格 2-bit 狀態編碼（`rtl/battleship_defs.vh`）
| 編碼 | 巨集名稱 | 說明 | 敵方盤對戰中顯示規則 |
| :--- | :--- | :--- | :--- |
| `2'b00` | `CELL_EMPTY` | 空海 | 顯示海面 |
| `2'b01` | `CELL_SHIP` | 有船（未受損） | **偽裝海面**；`S_GAME_OVER` 時揭露 |
| `2'b10` | `CELL_MISS` | 落空 | 顯示落水標記 |
| `2'b11` | `CELL_HIT` | 命中 | 顯示命中標記 |

### 標準艦隊定義（總血量 = 17 格）
| `ship_idx` | 艦艇名稱 | 格數 |
| :--- | :--- | :--- |
| `3'd0` | 航空母艦（Carrier） | 5 |
| `3'd1` | 戰艦（Battleship） | 4 |
| `3'd2` | 巡洋艦（Cruiser） | 3 |
| `3'd3` | 潛艇（Submarine） | 3 |
| `3'd4` | 驅逐艦（Destroyer） | 2 |

### 所有定義一覽

| 分類 | 巨集名稱與數值 | 用途與使用模組 |
| --- | --- | --- |
| **棋盤與艦隊幾何** | `BOARD_SIZE` (`4'd10`)、`MAX_COORD` (`4'd9`)、`TOTAL_HP` (`5'd17`)、`NUM_SHIPS` (`3'd5`) | 統一 10×10 邊界、座標鉗制上限、初始總血量與 5 艘船數量（`input_ctrl`、`board_mem`、`ship_checker`、`main_fsm`） |
| **2-bit 格子狀態編碼** | `CELL_EMPTY` (`2'b00`)、`CELL_SHIP` (`2'b01`)、`CELL_MISS` (`2'b10`)、`CELL_HIT` (`2'b11`) | 統一棋盤儲存與判讀標準（`board_mem`、`ship_checker`、`main_fsm`、`ai_engine`、`vga_renderer`） |
| **棋盤選擇碼** | `BOARD_PLAYER` (`1'b0`)、`BOARD_AI` (`1'b1`) | 切換讀寫對象為玩家盤或 AI 盤（`board_mem`、`ship_checker`、`main_fsm`、`vga_renderer`） |
| **擺船方向碼** | `ORIENT_H` (`1'b0`)、`ORIENT_V` (`1'b1`) | 統一水平向右（X 遞增）與垂直向下（Y 遞增）定義（`ship_checker`、`main_fsm`、`vga_renderer`） |
| **8 狀態 FSM 狀態碼** | `S_IDLE` (`3'd0`)、`S_PLACE_PLAYER` (`3'd1`)、`S_PLACE_AI` (`3'd2`)、`S_PLAYER_TURN` (`3'd3`)、`S_CHECK_WIN_P` (`3'd4`)、`S_AI_DELAY` (`3'd5`)、`S_AI_TURN` (`3'd6`)、`S_GAME_OVER` (`3'd7`) | 供主控切換流程、VGA 切換畫面與敵艦遮罩、HUD 顯示狀態燈（`main_fsm`、`vga_renderer`、`hud_ctrl`） |
| **勝負狀態碼** | `WIN_NONE` (`2'b00`)、`WIN_PLAYER` (`2'b01`)、`WIN_AI` (`2'b10`) | 傳遞對戰結果給終局畫面與 `LEDR[9:8]`（`main_fsm`、`vga_renderer`、`hud_ctrl`） |
| **預設延遲週期（50 MHz）** | `DEF_DEBOUNCE_CYCLES` (`20'd500_000`，10 ms)、`DEF_AI_DELAY_CYCLES` (`25'd25_000_000`，0.5 s) | 作為模組 `parameter` 的預設值，方便 Testbench 覆寫縮短模擬時間（`input_ctrl`、`main_fsm`、`top_battleship`）
|

---

## 3. 主控狀態機（`main_fsm`）狀態表

| 狀態碼 | 名稱 | 行為摘要 | 轉移條件 → 下一狀態 |
| :--- | :--- | :--- | :--- |
| `3'd0` | `S_IDLE` | 發出 `o_clear_all`、重置雙方血量為 `17`、`ship_idx = 0`、`winner = 2'b00` | `i_confirm_pulse` → `S_PLACE_PLAYER` |
| `3'd1` | `S_PLACE_PLAYER` | 游標／方向變動時觸發 `ship_checker` 更新 `o_place_valid`；按確認且合法時**鎖存座標**並逐格寫入玩家盤 `CELL_SHIP` | 5 艘寫完 → `S_PLACE_AI`；否則 `ship_idx + 1` |
| `3'd2` | `S_PLACE_AI` | 取 `i_rand_val` 送 `ship_checker` 檢查；合法則鎖存並寫入敵方盤，非法則重新抽樣 | 敵方 5 艘寫完 → `S_PLAYER_TURN` |
| `3'd3` | `S_PLAYER_TURN` | 查詢敵方盤目標格：`EMPTY` 寫 `MISS`、`SHIP` 寫 `HIT` 且 `ai_hp - 1`、`MISS/HIT` 則忽略 | 合法寫入完成 → `S_CHECK_WIN_P` |
| `3'd4` | `S_CHECK_WIN_P` | 檢查 `ai_hp == 0` | 歸零（`winner = WIN_PLAYER`）→ `S_GAME_OVER`；否則 → `S_AI_DELAY` |
| `3'd5` | `S_AI_DELAY` | 延遲計數 `AI_DELAY_CYCLES`（預設 0.5 秒），到期送出 `o_ai_req` | 計數完成 → `S_AI_TURN` |
| `3'd6` | `S_AI_TURN` | 等待 `i_ai_valid`，更新玩家盤並扣血，檢查 `player_hp == 0` | 歸零（`winner = WIN_AI`）→ `S_GAME_OVER`；否則 → `S_PLAYER_TURN` |
| `3'd7` | `S_GAME_OVER` | 鎖定盤面與勝方，VGA 揭露敵方剩餘船艦 | `i_confirm_pulse` 或 `i_func_pulse` → `S_IDLE` |

---

## 4. 各模組輸入輸出介面規格（Port List）

> 所有組員必須嚴格遵守下方訊號名稱、方向、位寬與觸發型態，未經組員 8 同意禁止擅自增刪接腳。

### 4.1 `input_ctrl`（組員 1：`rtl/input_ctrl.v`）
負責實體開關／按鍵兩級同步、產生全域同步重置、0~9 座標鉗制，以及按鍵防彈跳與單週期脈衝輸出。
- **參數**：`DEBOUNCE_CYCLES`（預設 `500_000`，即 10 ms；模擬時可覆寫縮短）

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `i_clk` | Input | 1 | Clock | 50 MHz 系統主時脈 |
| `i_sw` | Input | 10 | Level | 板載撥碼開關（`[3:0]` X、`[7:4]` Y、`[8]` 方向、`[9]` 重置 `1`=重置） |
| `i_key_n` | Input | 2 | Level | 板載實體按鍵（Active-Low，`[0]` 確認／開火、`[1]` 功能／重開） |
| `o_rst_n` | Output | 1 | Level | 經反相與兩級同步後的全域同步低電位重置訊號（`0` 重置、`1` 正常） |
| `o_cursor_x` | Output | 4 | Level | 鉗制於 `0~9` 的游標 X 座標（超過 `9` 自動鎖在 `9`） |
| `o_cursor_y` | Output | 4 | Level | 鉗制於 `0~9` 的游標 Y 座標（超過 `9` 自動鎖在 `9`） |
| `o_orient` | Output | 1 | Level | 經同步後的擺船方向（`0` 水平向右、`1` 垂直向下） |
| `o_confirm_pulse` | Output | 1 | Pulse | `KEY[0]` 按下經防彈跳與負緣偵測後的 1-cycle 正緣脈衝 |
| `o_func_pulse` | Output | 1 | Pulse | `KEY[1]` 按下經防彈跳與負緣偵測後的 1-cycle 正緣脈衝 |

---

### 4.2 `board_mem`（組員 2：`rtl/board_mem.v`）
以暫存器陣列實作雙 10×10 棋盤儲存（共 400 bits），採 **1 寫 4 讀（1W4R）** 架構，四組讀取埠皆為 0 週期組合邏輯，彼此獨立互不干擾。

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `i_clk` | Input | 1 | Clock | 50 MHz 系統主時脈 |
| `i_rst_n` | Input | 1 | Level | 同步低電位重置（重置時清空雙盤） |
| `i_clear_all` | Input | 1 | Pulse | 單週期全清訊號，將玩家盤與 AI 盤全數重設為 `CELL_EMPTY` |
| `i_wr_en` | Input | 1 | Level | 寫入致能（`1` 時於下個時脈正緣更新目標格） |
| `i_wr_board_sel` | Input | 1 | Level | 寫入盤選擇（`0` 玩家盤、`1` AI 盤） |
| `i_wr_x` | Input | 4 | Level | 寫入目標 X 座標（`0~9`，越界時忽略寫入） |
| `i_wr_y` | Input | 4 | Level | 寫入目標 Y 座標（`0~9`，越界時忽略寫入） |
| `i_wr_data` | Input | 2 | Level | 寫入的 2-bit 格子狀態編碼 |
| `i_rd_fsm_board_sel` | Input | 1 | Level | **讀取埠 1（`main_fsm` 專用）**：查詢盤選擇（`0` 玩家、`1` AI） |
| `i_rd_fsm_x` | Input | 4 | Level | **讀取埠 1**：查詢 X 座標（`0~9`） |
| `i_rd_fsm_y` | Input | 4 | Level | **讀取埠 1**：查詢 Y 座標（`0~9`） |
| `o_rd_fsm_data` | Output | 2 | Level | **讀取埠 1**：查詢格之 2-bit 狀態（組合邏輯即時輸出） |
| `i_rd_chk_board_sel` | Input | 1 | Level | **讀取埠 2（`ship_checker` 專用）**：查詢盤選擇（`0` 玩家、`1` AI） |
| `i_rd_chk_x` | Input | 4 | Level | **讀取埠 2**：查詢 X 座標（`0~9`） |
| `i_rd_chk_y` | Input | 4 | Level | **讀取埠 2**：查詢 Y 座標（`0~9`） |
| `o_rd_chk_data` | Output | 2 | Level | **讀取埠 2**：查詢格之 2-bit 狀態（組合邏輯即時輸出） |
| `i_rd_ai_x` | Input | 4 | Level | **讀取埠 3（`ai_engine` 專用，固定查玩家盤）**：查詢 X 座標（`0~9`） |
| `i_rd_ai_y` | Input | 4 | Level | **讀取埠 3**：查詢 Y 座標（`0~9`） |
| `o_rd_ai_data` | Output | 2 | Level | **讀取埠 3**：玩家盤查詢格之 2-bit 狀態（組合邏輯即時輸出） |
| `i_rd_vga_board_sel` | Input | 1 | Level | **讀取埠 4（`vga_renderer` 專用）**：查詢盤選擇（`0` 玩家、`1` AI） |
| `i_rd_vga_x` | Input | 4 | Level | **讀取埠 4**：查詢 X 座標（`0~9`） |
| `i_rd_vga_y` | Input | 4 | Level | **讀取埠 4**：查詢 Y 座標（`0~9`） |
| `o_rd_vga_data` | Output | 2 | Level | **讀取埠 4**：查詢格之 2-bit 狀態（組合邏輯即時輸出） |

---

### 4.3 `ship_checker`（組員 3：`rtl/ship_checker.v`）
負責檢查指定艦艇放在指定起點與方向時，是否超出 10×10 邊界或與現有船隻重疊，供玩家佈船與 AI 自動佈船共用。

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `i_clk` | Input | 1 | Clock | 50 MHz 系統主時脈 |
| `i_rst_n` | Input | 1 | Level | 同步低電位重置 |
| `i_chk_start` | Input | 1 | Pulse | 來自 `main_fsm` 的啟動檢查單週期脈衝（觸發時鎖存檢查參數） |
| `i_chk_board_sel` | Input | 1 | Level | 檢查對象盤（`0` 玩家盤、`1` AI 盤） |
| `i_chk_x` | Input | 4 | Level | 船艦起點 X 座標（`0~9`） |
| `i_chk_y` | Input | 4 | Level | 船艦起點 Y 座標（`0~9`） |
| `i_chk_orient` | Input | 1 | Level | 擺船方向（`0` 水平向右、`1` 垂直向下） |
| `i_chk_ship_idx` | Input | 3 | Level | 艦艇編號（對應長度 `0`:5、`1`:4、`2`:3、`3`:3、`4`:2） |
| `i_rd_chk_data` | Input | 2 | Level | 來自 `board_mem` 讀取埠 2 的當前掃描格狀態 |
| `o_rd_chk_board_sel` | Output | 1 | Level | 輸出至 `board_mem` 讀取埠 2 的盤面選擇 |
| `o_rd_chk_x` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 2 的掃描格 X 座標 |
| `o_rd_chk_y` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 2 的掃描格 Y 座標 |
| `o_chk_done` | Output | 1 | Pulse | 檢查完成單週期脈衝，通知 `main_fsm` 結果已就緒 |
| `o_chk_valid` | Output | 1 | Level | 合法旗標（`1` 無越界且無重疊、`0` 非法；維持至下次 `i_chk_start`） |

---

### 4.4 `main_fsm`（組員 4：`rtl/main_fsm.v`）
遊戲主控狀態機，統籌全遊戲流程、佈船寫入座標鎖存、重複開火防呆、AI 回合延遲與雙方血量／勝負計算。
- **參數**：`AI_DELAY_CYCLES`（預設 `25_000_000`，即 0.5 秒；模擬時可覆寫縮短）

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `i_clk` | Input | 1 | Clock | 50 MHz 系統主時脈 |
| `i_rst_n` | Input | 1 | Level | 同步低電位重置 |
| `i_cursor_x` | Input | 4 | Level | 來自 `input_ctrl` 的目前游標 X 座標 |
| `i_cursor_y` | Input | 4 | Level | 來自 `input_ctrl` 的目前游標 Y 座標 |
| `i_orient` | Input | 1 | Level | 來自 `input_ctrl` 的擺船方向 |
| `i_confirm_pulse` | Input | 1 | Pulse | 來自 `input_ctrl` 的確認／開火單週期脈衝 |
| `i_func_pulse` | Input | 1 | Pulse | 來自 `input_ctrl` 的功能／重開單週期脈衝 |
| `i_rd_fsm_data` | Input | 2 | Level | 來自 `board_mem` 讀取埠 1 的目標格狀態（開火前判定用） |
| `i_chk_done` | Input | 1 | Pulse | 來自 `ship_checker` 的檢查完成脈衝 |
| `i_chk_valid` | Input | 1 | Level | 來自 `ship_checker` 的佈船合法性結果 |
| `i_ai_valid` | Input | 1 | Pulse | 來自 `ai_engine` 的開火目標就緒脈衝 |
| `i_ai_target_x` | Input | 4 | Level | 來自 `ai_engine` 的合法開火 X 座標 |
| `i_ai_target_y` | Input | 4 | Level | 來自 `ai_engine` 的合法開火 Y 座標 |
| `i_rand_val` | Input | 8 | Level | 來自 `ai_engine` 的即時 LFSR 亂數（供 `S_PLACE_AI` 隨機佈船） |
| `o_game_state` | Output | 3 | Level | 目前 FSM 狀態碼（`0~7`，送往 `vga_renderer` 與 `hud_ctrl`） |
| `o_winner` | Output | 2 | Level | 勝負碼（`2'b00` 未定、`2'b01` 玩家勝、`2'b10` AI 勝） |
| `o_cur_ship_idx` | Output | 3 | Level | 佈船階段目前擺放的艦艇編號（`0~4`） |
| `o_place_valid` | Output | 1 | Level | 目前游標佈船預覽是否合法（`1` 綠框合法、`0` 紅框非法） |
| `o_player_hp` | Output | 5 | Level | 玩家剩餘未受損船格數（`0~17`） |
| `o_ai_hp` | Output | 5 | Level | AI 剩餘未受損船格數（`0~17`） |
| `o_clear_all` | Output | 1 | Pulse | 輸出至 `board_mem` 的單週期雙盤全清脈衝 |
| `o_wr_en` | Output | 1 | Level | 輸出至 `board_mem` 的寫入致能 |
| `o_wr_board_sel` | Output | 1 | Level | 輸出至 `board_mem` 的寫入盤選擇（`0` 玩家、`1` AI） |
| `o_wr_x` | Output | 4 | Level | 輸出至 `board_mem` 的寫入 X 座標 |
| `o_wr_y` | Output | 4 | Level | 輸出至 `board_mem` 的寫入 Y 座標 |
| `o_wr_data` | Output | 2 | Level | 輸出至 `board_mem` 的寫入 2-bit 狀態碼 |
| `o_rd_fsm_board_sel` | Output | 1 | Level | 輸出至 `board_mem` 讀取埠 1 的查詢盤選擇 |
| `o_rd_fsm_x` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 1 的查詢 X 座標 |
| `o_rd_fsm_y` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 1 的查詢 Y 座標 |
| `o_chk_start` | Output | 1 | Pulse | 輸出至 `ship_checker` 的啟動檢查脈衝 |
| `o_chk_board_sel` | Output | 1 | Level | 輸出至 `ship_checker` 的檢查盤選擇 |
| `o_chk_x` | Output | 4 | Level | 輸出至 `ship_checker` 的起點 X 座標 |
| `o_chk_y` | Output | 4 | Level | 輸出至 `ship_checker` 的起點 Y 座標 |
| `o_chk_orient` | Output | 1 | Level | 輸出至 `ship_checker` 的擺放方向 |
| `o_chk_ship_idx` | Output | 3 | Level | 輸出至 `ship_checker` 的艦艇編號 |
| `o_ai_req` | Output | 1 | Pulse | 輸出至 `ai_engine` 的請求開火座標單週期脈衝 |

---

### 4.5 `ai_engine`（組員 5：`rtl/ai_engine.v`）
內建永動 8-bit LFSR 偽亂數產生器，並在 AI 回合選出尚未受攻擊的玩家盤合法座標（含線性掃描保底機制）。

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `i_clk` | Input | 1 | Clock | 50 MHz 系統主時脈 |
| `i_rst_n` | Input | 1 | Level | 同步低電位重置（LFSR 須初始化為非零種子如 `8'hA5`） |
| `i_ai_req` | Input | 1 | Pulse | 來自 `main_fsm` 的開火決策請求單週期脈衝 |
| `i_rd_ai_data` | Input | 2 | Level | 來自 `board_mem` 讀取埠 3（玩家盤）的試探格狀態 |
| `o_rd_ai_x` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 3 的試探候選 X 座標 |
| `o_rd_ai_y` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 3 的試探候選 Y 座標 |
| `o_ai_target_x` | Output | 4 | Level | 確認為 `EMPTY` 或 `SHIP` 的最終合法開火 X 座標 |
| `o_ai_target_y` | Output | 4 | Level | 確認為 `EMPTY` 或 `SHIP` 的最終合法開火 Y 座標 |
| `o_ai_valid` | Output | 1 | Pulse | 決策完成單週期脈衝，通知 `main_fsm` 鎖存 `o_ai_target_x/y` |
| `o_rand_val` | Output | 8 | Level | 每週期持續更新的 LFSR 偽亂數輸出（供 `main_fsm` 佈船抽樣） |

---

### 4.6 `vga_renderer`（組員 6：`rtl/vga_renderer.v`）
產生標準 640×480 @ 60Hz VGA 同步時序，並即時映射像素座標至左右雙 10×10 棋盤、游標與擺船預覽框。

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `i_clk` | Input | 1 | Clock | 50 MHz 系統主時脈 |
| `i_rst_n` | Input | 1 | Level | 同步低電位重置 |
| `i_pixel_tick` | Input | 1 | Pulse | 25 MHz 像素更新致能脈衝（來自 `top_battleship`） |
| `i_game_state` | Input | 3 | Level | 目前 FSM 狀態碼（決定顯示模式及是否解除敵艦遮罩） |
| `i_winner` | Input | 2 | Level | 勝負結果（`S_GAME_OVER` 畫面標示勝方用） |
| `i_cursor_x` | Input | 4 | Level | 目前游標 X 座標（繪製選取框與佈船預覽起點） |
| `i_cursor_y` | Input | 4 | Level | 目前游標 Y 座標（繪製選取框與佈船預覽起點） |
| `i_orient` | Input | 1 | Level | 擺船方向（決定佈船預覽框延伸方向） |
| `i_cur_ship_idx` | Input | 3 | Level | 目前艦艇編號（決定佈船預覽框佔用格數） |
| `i_place_valid` | Input | 1 | Level | 擺放合法旗標（`1` 顯示綠框、`0` 顯示紅框） |
| `i_rd_vga_data` | Input | 2 | Level | 來自 `board_mem` 讀取埠 4 的該像素對應格狀態 |
| `o_rd_vga_board_sel` | Output | 1 | Level | 輸出至 `board_mem` 讀取埠 4 的查詢盤（左側玩家 `0`、右側 AI `1`） |
| `o_rd_vga_x` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 4 的對應格子 X 座標 |
| `o_rd_vga_y` | Output | 4 | Level | 輸出至 `board_mem` 讀取埠 4 的對應格子 Y 座標 |
| `o_vga_hsync` | Output | 1 | Level | VGA 水平同步訊號（負極性，正反器同步輸出） |
| `o_vga_vsync` | Output | 1 | Level | VGA 垂直同步訊號（負極性，正反器同步輸出） |
| `o_vga_r` | Output | 4 | Level | 4-bit 紅色類比輸出（消隱區強制為 `4'h0`，正反器輸出） |
| `o_vga_g` | Output | 4 | Level | 4-bit 綠色類比輸出（消隱區強制為 `4'h0`，正反器輸出） |
| `o_vga_b` | Output | 4 | Level | 4-bit 藍色類比輸出（消隱區強制為 `4'h0`，正反器輸出） |

---

### 4.7 `hud_ctrl`（組員 7：`rtl/hud_ctrl.v`）
驅動 DE10-Lite 板載 6 顆七段顯示器與 10 顆紅燈，提供即時座標、雙方血量與狀態除錯顯示。

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `i_clk` | Input | 1 | Clock | 50 MHz 系統主時脈 |
| `i_rst_n` | Input | 1 | Level | 同步低電位重置 |
| `i_game_state` | Input | 3 | Level | 目前 FSM 狀態碼 |
| `i_winner` | Input | 2 | Level | 勝負結果碼 |
| `i_cursor_x` | Input | 4 | Level | 目前游標 X 座標（`0~9`） |
| `i_cursor_y` | Input | 4 | Level | 目前游標 Y 座標（`0~9`） |
| `i_player_hp` | Input | 5 | Level | 玩家剩餘船格數（`0~17`） |
| `i_ai_hp` | Input | 5 | Level | AI 剩餘船格數（`0~17`） |
| `o_hex5` | Output | 7 | Level | Active-Low 七段顯示：游標 X 座標（`0~9`） |
| `o_hex4` | Output | 7 | Level | Active-Low 七段顯示：游標 Y 座標（`0~9`） |
| `o_hex3` | Output | 7 | Level | Active-Low 七段顯示：玩家血量十位數（`0~1`） |
| `o_hex2` | Output | 7 | Level | Active-Low 七段顯示：玩家血量個位數（`0~9`） |
| `o_hex1` | Output | 7 | Level | Active-Low 七段顯示：AI 血量十位數（`0~1`） |
| `o_hex0` | Output | 7 | Level | Active-Low 七段顯示：AI 血量個位數（`0~9`） |
| `o_ledr` | Output | 10 | Level | 板載 LED：`[2:0]` 狀態碼、`[9:8]` 勝負燈號、`[7:3]` 預留除錯 |

---

### 4.8 `top_battleship`（組員 8：`rtl/top_battleship.v`）
全系統頂層整合模組，產生 25 MHz `r_pixel_tick` 並連接上述 7 個子模組與 DE10-Lite 實體接腳。
- **參數**：`DEBOUNCE_CYCLES`、`AI_DELAY_CYCLES`（透傳至 `input_ctrl` 與 `main_fsm`，供頂層 Testbench 縮短模擬時間）

| 訊號名稱 | 方向 | 位寬 | 型態 | 功能說明 |
| :--- | :--- | :--- | :--- | :--- |
| `MAX10_CLK1_50` | Input | 1 | Clock | DE10-Lite 板載 50 MHz 系統時脈腳位 |
| `SW` | Input | 10 | Level | DE10-Lite 板載 10 顆撥碼開關 |
| `KEY` | Input | 2 | Level | DE10-Lite 板載 2 顆按鈕（Active-Low） |
| `LEDR` | Output | 10 | Level | DE10-Lite 板載 10 顆紅色 LED |
| `HEX0` ~ `HEX5` | Output | 各 7 | Level | DE10-Lite 板載 6 顆七段顯示器（Active-Low） |
| `VGA_HS` | Output | 1 | Level | DE10-Lite VGA 水平同步輸出腳位 |
| `VGA_VS` | Output | 1 | Level | DE10-Lite VGA 垂直同步輸出腳位 |
| `VGA_R` | Output | 4 | Level | DE10-Lite VGA 4-bit 紅色輸出腳位 |
| `VGA_G` | Output | 4 | Level | DE10-Lite VGA 4-bit 綠色輸出腳位 |
| `VGA_B` | Output | 4 | Level | DE10-Lite VGA 4-bit 藍色輸出腳位 |

---

## 5. 關鍵硬體設計鐵則

- **佈船寫入防斷裂**：`main_fsm` 寫入多格船身前必須先鎖存起點 `(X, Y, orient)`，禁止直接吃即時變動的游標線。
- **VGA 消隱歸零與同步輸出**：超出 640×480 可視區時 `o_vga_r/g/b` 強制輸出 `4'h0`，且 RGB 與 `HSYNC/VSYNC` 皆經正反器輸出。
- **AI 防固定與防死鎖**：LFSR 初始值不可為 `8'h00` 且須永動運轉；隨機抽樣連續碰撞達上限（如 64 次）時，改採線性掃描找下一格未射擊座標。
- **七段顯示器規格**：DE10-Lite `HEX0~HEX5` 為 **Active-Low（`0` 亮、`1` 滅）**；血量上限 17 採簡單比較減法轉十進位即可，免除除法器。

---

## 6. 八人分工對照表

| 組員 | 負責檔案 (`rtl/` & 專案管理) | Testbench (`tb/`) | 驗證重點 |
| :--- | :--- | :--- | :--- |
| 組員 1 | `input_ctrl.v` | `tb_input_ctrl.v` | 座標鉗制 0~9、`SW[9]` 同步重置、按鍵單週期 Pulse |
| 組員 2 | `board_mem.v` | `tb_board_mem.v` | 1 寫 4 讀不衝突、`i_clear_all` 單週期全清 |
| 組員 3 | `ship_checker.v` | `tb_ship_checker.v` | 5 艘船邊界與重疊檢查、多週期掃描結果正確 |
| 組員 4 | `main_fsm.v` | `tb_main_fsm.v` | 座標鎖存寫船、重複開火忽略、扣血與 `S_GAME_OVER` |
| 組員 5 | `ai_engine.v` | `tb_ai_engine.v` | 永動 LFSR、連抽 100 次零重複、線性掃描保底 |
| 組員 6 | `vga_renderer.v` | `tb_vga_renderer.v` | 640×480 時序、消隱歸零、對戰中隱藏敵艦 |
| 組員 7 | `hud_ctrl.v`（兼文件／二階音效） | `tb_hud_ctrl.v` | Active-Low 七段轉碼、血量十進位、LED 狀態燈 |
| 組員 8 | `top_battleship.v`, `battleship_defs.vh`, `constraints/` | `tb_top_battleship.v` | 頂層接線、全系統整合模擬、`.qsf`/`.sdc`、PR 審核與燒錄 |