# K70 Pro Native PCC DC Dimming (`k70pro_force_dc`)

面向 **Redmi K70 Pro (`manet`)** 的**零常驻挂载**原生 HAL 类 DC 调光模块（支持 KernelSU / APatch / Magisk）。

> **不包含任何小米/华星原厂专有配置文件**：模块在安装时与 OTA 更新后，直接读取用户本机 `/odm/etc/mdss_dsi_n11u_42_02_0a_dsc_cmd_mi.xml`，动态仅修改 `<miBrightness>` 下的 3 个核心参数并计算安全系数。

---

## 核心特性

- **启用原生 `libmiBrightness.so` PCC DC 调光**：将 `<DCType>` 从 `1`（本面板不支持的 IC DC）切换为 `2`（原生 DPU PCC DC），保持 `<DcDimmingEnable>0</DcDimmingEnable>` 以避开已移除的 `display.qservice` 调用。
- **修复原厂 `PccDCCoeff` 黑屏问题**：在 HyperOS 4.0（Android 17）的 `libmiBrightness.so` 中，实测 `SetPCCConfigDC` 的计算公式为：

  ```text
  pcc = min(1.0, (coeff[2] * bl) / autoMaxBl + coeff[3])
  ```

  原厂残留值 `5.556E-4` 在低亮度下会算出 `~0.00004` 导致黑屏。本模块根据本机 XML 的 `PanelMaxDbv`、`ManualMaxBl`、`autoMaxBl` 动态算出无缝衔接系数（例如 K70 Pro 在 `DC_DBV_THRESH=360`、`PCC_MIN_PCT=15` 下自动生成 `9.671 0.15 9.671 0.15`）。
- **零常驻挂载（Zero-Persistent-Mount）**：
  1. `post-fs-data.sh` 在 `vendor.displayfeatureaidl-hal` 启动前临时 `mount --bind` 单文件 `mi.xml`；
  2. `service.sh` 等待 `sys.boot_completed=1` 及 `displayfeature_aidl` 服务就绪并完成读取后，立刻 `umount` 卸载（通过 `/odm` 的 `shared` 传播在 `init`、`zygote_next`、`zygote64` 及应用命名空间中均**零残留挂载**）；
  3. 避免常驻 OverlayFS 在 Android 17 `zygote_next` 原生隔离进程检测（如 Duck Detector `Mount` 项）中暴露 `source=KSU`。
- **OTA 自适应 & 参数可调**：每次重启若检测到系统版本（`ro.build.version.incremental`）、面板 XML 大小或 `config.sh` 变化，会自动基于新版原厂 XML 重新生成 `mi.xml`。
- **管理器一键开关**：内置 `action.sh`，在 KernelSU / APatch 管理器中点击 **Action（执行操作）** 即可开关 DC 调光并记忆状态（写入/移除 `dc_off` 标记）。
- **兼容 `late-load` 临时 Root 与 `ksud soft-reboot` 软重启**：内置 `late-load.sh` 并自动检测是否处于软重启 / 晚加载窗口，必要时热重启 `vendor.displayfeatureaidl-hal` 以重载内存配置（冷开机完全不触发）。

---

## 实测环境

- **机型 / 代号**：Redmi K70 Pro (`23117RK66C` / `manet`)
- **屏幕面板**：CSOT C8 (`mdss_dsi_n11u_42_02_0a_dsc_cmd`)
- **系统版本**：HyperOS `OS4.0.3.0.XNMCNXM`（Android 17，API 37）
- **Root 环境**：KernelSU + `hybrid_mount` v6.2.6（本模块零挂载，不依赖 `hybrid_mount`）
- **实测效果**：开启后低亮度（`screen_brightness=20` / `10` / 锁屏 `DIM`）下 `/sys/class/backlight/panel0-backlight/brightness` 均稳锁 **`360`**（高于实测 PWM/DC 临界点 `344`），关闭后同一档位 `brt=10` 会立即跌至 `26`。

---

## 安装与参数调节

1. 从 Releases 下载 `k70pro-force-dc-v2.1.0.zip`（或按下方说明自行打包）。
2. 在 KernelSU / APatch / Magisk 中刷入并重启。
3. 如需微调亮度下限，编辑 `/data/adb/modules/k70pro_force_dc/config.sh`（**无需重刷，重启自动重算生效**）：

   ```sh
   DC_DBV_THRESH=360      # 硬件 DBV 下限（范围 100..1000；实测临界约 344，推荐 355..365）
   PCC_MIN_PCT=15         # 最低亮度 PCC 系数百分比（范围 5..50，切勿设 0 防黑屏）
   AUTO_ENABLE=1          # 开机自动开启（1=开启，0=默认关闭仅手动切换）
   ALLOW_OTHER_DEVICE=0   # 安全锁，非 manet 默认禁止安装
   ```

4. **诊断日志**：查看 `/data/adb/modules/k70pro_force_dc/last_boot.log`，正常应包含：
   - `mount_ret=0`
   - `still_mounted=0`
   - `dc_en=true`
   - 若通过 `ksud soft-reboot` 或 `late-load` 启动，还会额外记录 `reloaded hal old_pid=... new_pid=...`

---

## 临时 Root（`late-load`）与软重启（`ksud soft-reboot`）支持

从 **v2.1.0** 起，本模块已支持 KernelSU 标准的 `late-load`（晚加载）和 `ksud soft-reboot`（模拟软重启）：

- **工作机制**：`post-fs-data.sh`（同时被 `late-load.sh` 调用）在完成临时 `bind mount` 后，若检测到 `vendor.xiaomi.hardware.displayfeature_aidl-service` 已在运行（说明是软重启 / 晚加载而非冷开机），会在当前窗口自动热重启一次 `vendor.displayfeatureaidl-hal` 让其重载 `mi.xml`；随后 `service.sh` 照常自动卸载（`still_mounted=0`）并开启 DC。
- **冷开机零影响**：冷开机时该 HAL 尚未启动，检测为空，直接跳过热重启逻辑。
- **适用边界**：需要临时 Root 工具遵循 KernelSU 标准触发 `late-load.sh` / `post-fs-data.sh` + `service.sh` 生命周期；仅做 `killall zygote` 的非标准软重启脚本或免 Root / Shizuku 均不适用。

---

## 已知限制与注意事项

1. **无系统设置 UI 开关**：为保持零常驻挂载，本模块不修改/挂载 `/product/etc/device_features/manet.xml`；如需临时开关，请在 Root 管理器里使用 **Action 按钮**，或执行：
   ```sh
   su -c 'service call displayfeature 1 i32 20 i32 0 i32 255 null' # 关闭
   su -c 'service call displayfeature 1 i32 20 i32 1 i32 255 null' # 开启
   ```
2. **OLED 物理特性**：PCC 类 DC 调光在极低亮度下可能伴随轻微灰阶断层、色彩偏移或亮度不均，属于 OLED 低电流/数字降亮度物理特性。
3. **跨版本风险**：`SetPCCConfigDC` 公式与 `displayfeature` Binder 事务号 `1`（`setScreenEffect(20, val, 255, null)`）仅在 HyperOS 4.0（Android 17）上实测确认，其它 HyperOS 大版本可能存在差异。
4. **安全锁**：默认强制校验 `manet` 与 `mdss_dsi_n11u_42_02_0a_dsc_cmd_mi.xml`，其它设备除非自行核实 HAL 实现一致，否则请勿强行修改 `ALLOW_OTHER_DEVICE=1`。

---

## 安全回滚 / 救砖

- **临时关闭**：KernelSU / APatch 点击模块 **Action**，或在 shell 执行 `su -c 'setprop persist.vendor.dc_backlight.enable false'`。
- **完全卸载**：在管理器卸载重启，或进 KernelSU 安全模式 / 执行以下命令后重启：
  ```sh
  su -c 'rm -rf /data/adb/modules/k70pro_force_dc && setprop persist.vendor.dc_backlight.enable false'
  ```

---

## 从源码构建

仅依赖 Python 3 标准库（无第三方依赖）：

```bash
python build.py
```

输出文件：`dist/k70pro-force-dc-v2.1.0.zip`（脚本会自动拦截任何意外混入的 `mi.xml` / 日志 / 状态标记，并强制规范化 LF 行尾与 POSIX 文件权限）。

---

## English Summary

`k70pro_force_dc` enables native Xiaomi `libmiBrightness.so` PCC DC dimming (`DCType=2`) on the **Redmi K70 Pro (`manet`, CSOT C8 `n11u_42_02_0a`, HyperOS 4.0 / Android 17)** without shipping any proprietary Xiaomi XML files and without leaving any persistent mount behind:

- Dynamically patches the user's own `/odm/etc/mdss_dsi_n11u_42_02_0a_dsc_cmd_mi.xml` during install and after OTAs or `config.sh` edits.
- Replaces stock `PccDCCoeff` (which would cause a black screen under `min(1.0, coeff[2]*bl/autoMaxBl + coeff[3])`) with dynamically calculated safe coefficients.
- Temporarily bind-mounts `mi.xml` in `post-fs-data.sh` and unmounts it in `service.sh` once `vendor.xiaomi.hardware.displayfeature_aidl-service` finishes initializing, leaving 0 residual mounts across `init`, `zygote_next`, and app namespaces.
- Includes `late-load.sh` and automatic HAL reload inside `post-fs-data.sh` when `vendor.displayfeatureaidl-hal` is already running, enabling verified KernelSU `late-load` and `ksud soft-reboot` support without affecting cold boots.
- Includes `action.sh` for 1-tap toggling in KernelSU / APatch Manager.

---

## 免责声明 / Disclaimer

本模块仅用于技术研究与个人设备调试，修改显示 HAL 配置存在屏幕异常或无法正常显示的风险，使用前请确认掌握安全模式/卸载回滚方法。项目采用 [MIT License](LICENSE) 开源。
