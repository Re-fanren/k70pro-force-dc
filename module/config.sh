# K70 Pro Native PCC DC Dimming configuration
# 修改后无需重刷，重启后 post-fs-data.sh 会自动重新生成 mi.xml 并生效。
# Changes take effect on next reboot automatically (re-patched in post-fs-data.sh).

# 硬件 DBV 下限阈值 (允许范围: 100..1000)
# Redmi K70 Pro (manet / CSOT C8 n11u_42_02_0a) 实测 PWM/DC 临界点约 344，推荐 355..365。
DC_DBV_THRESH=360

# 最低亮度时的 PCC 系数百分比 (允许范围: 5..50，切勿设 0 防黑屏)
# 15 表示最低亮度保留约 15% 的相对输出；想更暗可尝试 8..10。
PCC_MIN_PCT=15

# 开机是否自动开启 DC 调光 (1=自动开启，0=默认关闭，仅通过管理器 Action 手动切换)
# 若在管理器中点击 Action 主动关闭，会写入 dc_off 标记，重启后保持关闭。
AUTO_ENABLE=1

# 安全锁：默认仅允许 Redmi K70 Pro (manet) 且存在指定面板 XML。
# 其它机型/面板仅在确认 libmiBrightness.so 行为一致时自行设为 1，风险自负。
ALLOW_OTHER_DEVICE=0
