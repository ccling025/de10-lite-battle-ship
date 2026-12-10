## 基本資訊
- **負責組員與模組**：（例：陳清琳 / `rtl/top_battleship.v`）
- **對應分支**：（例：`feat/top_battleship`）
- **目標里程碑**：
  - [ ] 12/15 第一波點燈（I/O、HUD、靜態雙盤與游標）
  - [ ] 12/17 P0 核心完工
  - [ ] 12/24 P1 延伸功能
  - [ ] 01/01 P2 延伸功能（Final Check）
  - [ ] Bug 修復／文件更新

## 本次修改內容
- （簡述本次實作的功能、修復的問題，若為 12/15 階段性交付請註明尚未實作的部分）

---

## 合併前自我檢查（請逐項確認並勾選(在框框裡打x)）

### 1. 硬體規格與程式規範
- [ ] Port List 與 `docs/spec_p0.md` 完全一致（未私自增刪接腳名稱、方向或位寬）
- [ ] 已引入 `` `include "battleship_defs.vh" ``，且遵守命名規範（`i_`、`o_`、`r_`、`w_`）
- [ ] 遵守單一 50 MHz 時脈 `i_clk` 與同步低電位重置 `always @(posedge i_clk) if (!i_rst_n)`
- [ ] 本次提交之核心 Verilog 邏輯與 Testbench 為本人確實理解原理後撰寫

### 2. Git 領地與檔案清潔
- [ ] 僅修改自己負責的 `rtl/`、`tb/`（或指定文件）檔案，未改動他人模組
- [ ] 未改動組長維護的共用檔（`top_battleship.v`、`battleship_defs.vh`、`constraints/`、`quartus/`）
- [ ] 已檢查 Changes 清單，未夾帶 Quartus 或模擬暫存檔（`db/`、`output_files/`、`.sof`、`.rpt`、`.vcd`、`.vvp` 等）

### 3. 編譯與模擬驗證
- [ ] 程式碼可通過編譯且無語法錯誤或嚴重 Warning（無非預期 Latch）
- [ ] 已通過該模組的單元 Testbench 模擬（`err_cnt == 0` 印出 `[PASS]`）

---

## 模擬驗證證據
請貼上終端機跑出 [PASS] 的 Log 文字，或直接將關鍵波形截圖拖曳至此處
```text
（貼上模擬通過 Log，或刪除本區塊改貼波形截圖）