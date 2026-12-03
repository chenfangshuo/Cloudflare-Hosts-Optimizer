# Changelog

## 0.6.5 - 2026-12-03

- 注册定时任务时拒绝显式 `-HostsPath`，避免误写系统 hosts。网卡查询失败时，写入、DryRun 和 Plan 默认在测速前中止。
- DNS 回退后，报告和 JSON 计划会指出仍然生效的手工 hosts 行。首次运行 Doctor 可以正确检查尚无托管条目的 hosts。
- 菜单确认导入时合并本次预览的域名。首次 hosts 快照带独立校验清单，可用 `-RollbackFrom` 指定恢复。
- 内置延迟扫描复用本轮已确认的机房代号，减少重复的公共端点请求。

## 0.6.4 - 2026-11-08

本版处理 Codex 全工程评审发现的边界问题；正常网络与正常 hosts 下的行为不变。

### Fixed

- **并发替换窗口**：正常写入和回滚在 `File.Replace` 前再核对一次目标哈希；替换后读回
  不一致时不再用备份自动覆盖当前文件（那会丢掉其他程序刚保存的内容），改为保留当前
  内容，并把这次事务标记为“未验证的最新提交”（`postHash` 仍用本次 `intendedHash`），
  默认回滚不会跳过它退回更早版本。
- **回滚的保护集合**：自动和显式回滚都在调用前把备份目录里会参与选择的 `.bak` 和
  `.json` 纳入报告写盘保护；回滚因覆盖保护失败时，报告也不会覆盖清单。
- **curl 版本查询**：加 `-q`，不读用户的 `.curlrc`（配置里的 `stderr=` 会截断文件）。
- **单次复核 429**：保留基线时也把域名加入合并阶段的保留集合，区块外手工行不再被加
  接管注释。
- **回滚清单保护**：`-RollbackFrom <bak>` 时把 `<bak>.json` 一起纳入输出碰撞检查；
  自动回滚选中的备份和清单也会在写报告前参与检查；入口的输入集合提前生效，参数错误、
  Doctor 等提前退出路径同样受保护。
- **导入路径碰撞**：`Import-Domains.ps1` 拒绝把输出写到来源文件或系统 hosts；
  `-MergeTarget` 也不能指向系统 hosts。
- **URL 回显**：探测/测速地址的格式错误不再回显完整 URL；Doctor 和端点预检只显示主机名。
- **IPv4-mapped 地址**：`::ffff:a.b.c.d` 与 `a.b.c.d` 在预算、去重和复核比较中按同一地址
  处理，避免同一物理 IP 被发超过 2 次 HEAD。
- **基线诊断 GET**：固定在 HEAD 实际落到的地址上；地址不一致或 HEAD 没有 `RemoteIp`
  时判 `unverified`，不再用另一条边缘的 1034 解释当前地址。
- **旧版 curl**：`--max-filesize` 在 8.4.0 之前对 chunked 响应无效；低于该版本或版本
  未知时跳过 403/503 的诊断 GET，保守判 `unverified`。
- **复核阶段的 429**：复核同样计入连续限流；连续 2 次跳过该域名，单次则保留基线、
  不当作“基线失败”去切换。
- **跳过域名的区块外行**：`-SkippedDomains` 同时覆盖已加标签和未加标签两种行，本轮
  不再改写或解除注释。

### Changed

- 无新增参数；请求预算和 hosts 输出格式不变。

## 0.6.3 - 2026-11-07

本版补一个限流保护：站点连续返回 429 时，本轮放过这个域名，不再继续敲门。

### Added

- **连续 429 跳过该域名**：429（Too Many Requests）归为独立的 `throttled`，不参与候选排名、
  不触发 403/503 的诊断 GET。同一域名按探测顺序连续 2 次 429 就停止剩余探测，本轮不切换、
  不写 hosts，也不会被 `-Prune` / `-DropUnreachable` 删除；报告里显示“跳过”并单独列出原因。
  中间只要有一次正常响应就清零，不会因为零散两次 429 放弃整个站点。请求预算只减不增。

## 0.6.2 - 2026-11-07

本版修一个会直接影响使用体验的判定问题：域名有多条 A 记录时，切换前复核可能落到另一条
地址，被当成“基线换了 IP”而放弃切换。

### Fixed

- **多 A/AAAA 域名的切换前复核**：复核基线改为按首次基线解析到的 IP 用 `--resolve`
  固定（IPv6 用方括号写法），两次 HEAD 落在同一条边缘上；不再因为 DNS 轮询或双栈选路把
  “候选快一倍”误判成“复核时基线换了 IP”而放弃切换。`ip-changed` 守卫保留
  （`--resolve` 没生效时仍不切换）。每个边缘 IP 最多 2 次 HEAD 的预算不变。

## 0.6.1 - 2026-11-01

本版没有功能变化，是 0.6.0 的发布收尾：更新 0.6.1 的演示截图，并补齐此前没有现场
覆盖的验证（UAC 取消、管理员沙箱写入/回滚、PowerShell 7.0、真实菜单流程等）。

### Changed

- `docs/images/menu.png`、`docs/images/run.png` 更新为 0.6.1 演示；run.png 使用
  v0.6.1 的沙箱备份位置（仓库 `backup\targets\...`），用户名/临时路径已脱敏。

### Fixed

- 沙箱 `-HostsPath` 的写入和回滚不再调用 `ipconfig /flushdns`；非管理员沙箱运行
  不会再出现“需要提升权限”的刷缓存警告。系统 hosts 仍会刷新 DNS。
- 写入成功的控制台提示只显示备份文件名；完整备份路径写入报告日志，避免超长绝对
  路径把终端输出拉得很宽。

## 0.6.0 - 2026-11-01

本版没有新增功能，是对 0.5.6 评审修复的一次收敛：删掉不再需要的防御和重复代码，
把备份来源的信任边界收窄到明确的一处。

### Security

- **系统 hosts 的自动回滚只信 ProgramData 备份目录**：应用根固定为
  `%ProgramData%\Cloudflare-Hosts-Optimizer`，备份目录为 `...\backup`；检查应用根和
  备份目录的 owner/写类 ACE、逐级 ReparsePoint，以及 `%ProgramData%` 父目录的
  删除/改权限。仓库 `backup` 和其他位置对系统 hosts 一律不可信，只能用
  `-RollbackFrom <文件> + -AllowUntrustedBackup` 显式恢复。
- **不再把旧备份“加固后升级”为可信**：已存在但不可信的目录直接失败，不执行
  “先 icacls 修复再继续”；旧 `.bak`/`.json` 通不过来源检查就跳过。加固只能证明
  “现在谁能改文件”，不能证明内容在加固前没有被改过。
- **候选清单在进入排序/覆盖保护/pending 恢复前检查**：所有会参与决策的 `.bak` 和
  `.json` 都做轻量 owner/写类 ACE/ReparsePoint 检查，避免未选中的伪造清单提供
  `postHash` guard 或驱动 pending 恢复。
- **计划任务归属只接受本工具生成的入口形状**：锚定宿主前缀正则，要求 `-File` 目标
  token 有结束边界；`-Command`、隐式 `.ps1`、未知开关、`"x.ps1".other.ps1` 拼接
  都不会被误认。精确任务名、通配符拦截、按对象删除保持不变。

### Changed

- 系统 hosts 的备份目录不可用/不可信时**直接中止写入**，不再回退到项目目录；
  沙箱 `-HostsPath` 只用仓库 `backup\targets\<hash>`，不碰 ProgramData。
  v0.5.6 已落在 ProgramData `targets\<hash>` 的沙箱历史不会被新位置自动发现，
  需要时用 `-RollbackFrom` 人工恢复。
- 删除 manifest 里只写不读的 `txnId`、`verified`、`recoveredAt`、`domains`
  （`domains` 会把站点清单写进备份目录）；`$w.Verified` 返回值和替换后校验行为不变。
- `last-run.json` 只服务菜单显示，去掉全局互斥锁和原子替换；写坏时菜单回退到
  “上次报告时间”，下一次有提交的运行会重新生成。
- 删除无调用方的进度助手、Probe 死参数、CFST 不可达的大小检查，以及菜单里重复的
  pwsh 查找/暂停/参数序列化。
- `docs/`、`CLAUDE.md` 的备份信任说明改为新模型；`CONTRIBUTING.md` 删掉已经过期的
  `docs/images/` export-ignore 说明。

### Fixed

- `.bak` 轮换时同时删除对应的 `.json`，不再无限堆积。
- 回滚路径的全局互斥锁现在会 `Dispose()`。
- 备份目录不再只在新建时加固；已存在的备份目录每次使用前都复查 ACL。
- 备份根路径比较带目录分隔符边界，`Cloudflare-Hosts-Optimizer-evil` 不会混入。
- 相对 `-HostsPath` / `-RollbackFrom` 以及报告、计划、缓存、域名文件路径现在按
  PowerShell 当前位置解析一次，读取、写入、替换和清单记录使用同一个绝对路径，
  不会因为进程 CWD 与 PowerShell 位置不同而改到另一个同名文件。
- 新建备份目录不再使用 `New-Item -Force` 复用竞态中出现的路径；创建冲突直接中止，
  并在调用 takeown/icacls 之前再次拒绝 ReparsePoint。
- Doctor 的任务脚本检测复用宿主入口解析：支持 `-f`，`-Command` 内容里的 `-File`
  和闭引号后拼接的后缀不会被误认；无法识别入口时显示 WARN 而不是正常。

## 0.5.6 - 2026-11-01

本版全部来自一次独立全工程评审（4 P0 / 3 P1 / 5 P2），没有新增功能。

### Security

- **输出路径不能再覆盖 hosts**（P0）：`-ReportPath`/`-PlanPath`/`-ColoCachePath` 与
  `-HostsPath`/`-DomainsFile`/`-RollbackFrom`（或互相之间）指向同一个文件时，在入口直接
  拒绝并退出码 2，参数错误后也不会再往那个路径写报告。用卷序列号 + FileIndex 比较文件身份，
  能识别大小写、相对路径、硬链接和符号链接；查不到身份时按"无法确认"拒绝。
- **卸载计划任务不再接受通配符**（P0）：`-UninstallTask -TaskName '*'` 原来会把 `*` 交给
  `Unregister-ScheduledTask`，可能删掉根目录下其他程序的任务。现在先校验全部名字，再按
  精确名称匹配，并核对任务动作确实是本脚本；数组里有一个非法名时一个都不删。
- **回滚只信任可信来源**（P0）：系统 hosts 的自动回滚只接受所有者是 SYSTEM/Administrators/
  TrustedInstaller、且普通用户没有写/删除/改权限的目录与文件（含父目录的删除/替换权和
  reparse point）；查不到 ACL、icacls 失败一律按不可信处理。旧目录/legacy 备份需要人工恢复时，
  用新增的 `-RollbackFrom <文件> -AllowUntrustedBackup`，`-Force` 不再兼任"信任来源"。
- **凭据不再进日志**（P0）：非法域名的错误信息原来会把用户输入的完整 URL（可能带 passkey）
  原样打进控制台和 `last-report.txt`。现在只输出 `scheme://host` 或主机名，解析不了的输入
  显示 `<已隐藏>`；异常出口统一脱敏 URL userinfo/查询参数；`domains.txt` 的非法项改成
  "行号 + 安全预览"。报告头部增加"含站点清单，分享前请检查"提示。
- **TUN 守卫覆盖所有会访问目标站的模式**（P1）：DryRun/Plan 原来被豁免，但它们同样会真实
  请求站点；现在写入、DryRun、Plan 都默认中止，只有 `-Force` 才继续。

### Fixed

- **事务状态改成两阶段**（P1）：备份清单先写 `state=pending` + `intendedHash`，`File.Replace`
  成功后才原子升级为 `committed` 并写入实际 `postHash`。替换成功后的元数据失败不再被报成
  "未提交"；回滚时 `pending` 只有在当前 hosts 等于它的 `intendedHash` 时才按已替换处理，
  等于 `preHash` 的一律不算完成，避免把"没写完的 B→C"当成最新事务而拒绝恢复上一版。
- **每 IP 最多 2 次 HEAD 真正落地**（P1）：逐域名循环按实际 `RemoteIp` 记账（失败的探测也
  算尝试），基线复核解析到别的 IP（候选、第三个地址、IPv6）时本次不切换，不再出现同一 IP
  收到 3 次 HEAD。
- **备份目录不可写时回退**（P2）：`ProgramData` 目录存在但建不了子目录或写不进时，回退到
  项目目录；回滚查找改用"只算路径不创建"的候选列表，同时扫描两个位置，并区分沙箱与系统
  hosts 的信任要求。
- **计划任务参数引用**（P2）：按 Windows 命令行规则序列化（含末尾反斜杠翻倍），安装时把
  `DomainsFile`/`CfstPath`/`ColoCachePath`/`ReportPath` 的相对路径按调用者目录绝对化；
  `D:\cfst\` 这类路径不会再被转义成 `D:\cfst"`。
- **时间类型与精度**（P2）：PowerShell 7.5+ 把 ISO 时间直接反序列化成 `DateTime`，
  `RunSummary` 和机房缓存再转字符串会丢毫秒/时区（同秒提交排错序、UTC+8 下 14 天缓存算错）。
  现在直接接受对象、内部统一 UTC 比较，菜单显示转回本地时间。
- **切换阈值边界**（P2）：改用未舍入的百分比与毫秒判定（14.96% 不再四舍五入成 15.0），
  并留极小浮点容差，让恰好 15%/30ms 通过；舍入只用于显示。
- **单个菜单动作失败不再结束会话**（P2）：查看被占用/不可读的报告、动作抛错时回到菜单，
  不再直接 `exit 1`。
- 菜单状态栏：`"$dim当前是普通权限…"`、`"$yellow0 个"`、`"$redhosts 结构异常"` 会被 PowerShell
  当成一个变量名解析（CJK 和数字都是合法的变量名字符），导致普通权限提示整段丢失、0 的计数
  变成空白、hosts 结构异常时丢掉 "hosts" 字样和红色。改用 `${var}` 形式，并补三条回归测试。

### Changed

- 文档：`docs/` 由 8 个文件合并为 `guide.md`（用法与参数）、`design.md`（原理与 hosts 安全）、
  `faq.md`；发布流程并入 `CONTRIBUTING.md`；README 中英文改为 6 节漏斗，并加菜单截图、
  逐站决策表截图和流程图。
- 文档口径：TUN、Doctor"只读"、备份回退、复核条件、HEAD/诊断 GET 的预算单位、
  `SpeedTestUrl` 是否由工具认证、提权结果写报告的范围，都改成与实现一致的说法。
- 发布包不再排除 `docs/images`，解压后的 README 图文完整（约 +350KB）。
- 演示截图 `run.png` 里的本机用户名和临时路径已替换为 `C:\CFO-Demo\...`。

### 复核补充（第二轮，同一版本）

- 输出旁路：受保护输入**始终包含系统 hosts**（沙箱 `-HostsPath` 不能把它排除在外）；
  机房缓存的临时文件改成不可预测名称并在落盘前复核，预检后被换成输入硬链接也不会截断输入；
  两个输出完全同路径/互为硬链接时不再被调用方的过滤逻辑漏掉。
- 切换前复核：基线复核失败时仍然要验证候选（早先一次成功不能替代这一次）；
  复核请求只要落到不同 IP——包括返回 401/403/1034 的场景——本次就不切换。
- 事务：读回哈希失败时用 `intendedHash` 作为覆盖保护参考，正常回滚不再被迫加 `-Force`；
  pending 恢复结果写回备份清单，连续两次回滚不会退到更早的版本。
- 来源信任：进入排序和覆盖保护之前就检查每份 `.bak`/`.json`（guard 也可能来自未选中的清单）；
  显式备份文件同样检查父链与信任根的父目录；识别 GENERIC_ALL/GENERIC_WRITE 并忽略 InheritOnly ACE。
- `-AllowUntrustedBackup` 现在必须配合 `-RollbackFrom`，不能再用于自动挑选不可信备份。
- 计划任务归属改为解析实际 `-File` 目标，参数标签里出现脚本名不算。
- CLI 测试改在临时源码副本里运行，不再写真实仓库的 `last-run.json`。

### 复核补充（第三轮，同一版本）

- 文件的**直接父目录**现在也进入信任链（之前从祖父目录开始，父目录有删除/替换权时仍会接受）。
- `-AllowUntrustedBackup` 只放宽用户点名的那一份 `.bak` 及其 `.json`；自动扫描目录和其他清单
  仍走正常信任检查，不能被未授权清单提供覆盖保护。
- 计划任务归属按 pwsh 的入口模式解析：只有宿主实际选择 `-File` 且文件名一致才算；
  `-Command`/`-EncodedCommand` 内容里的 `-File` 不再误判。
- 任务归属只接受本工具生成的宿主参数形态：隐式脚本入口、`-CommandWithArgs` 和未知开关后面
  出现的 `-File` 都不再被当成 pwsh 入口，避免误删同名但属于其他工具的任务。

## 0.5.5 - 2026-11-01

### Fixed

- 任务菜单：计划任务查询抛错时显示“任务状态：未知（查询失败…）”并回到菜单，不再让异常
  冒到主菜单导致整个菜单退出；查询失败时不会自动追加 `-TaskForce`，也不会误报“没有任务”。
- 任务菜单：首次安装 AutoApply 恢复原有确认（提示会按计划自动写入 hosts），并与同名任务
  覆盖确认合并成一次提问；普通权限和管理员两条路径在确认被拒绝时都不会启动子进程；
  安装/卸载失败回到菜单，不再退出。
- 提权：`Get-PwshPath` / `Get-OptimizerPwshPath` 不再直接依赖 .NET 6 才提供的
  `Environment.ProcessPath`（PowerShell 7.0 上不存在），补充 PATH 之外的常见安装位置；
  提权子窗口统一使用启动时解析好的 pwsh 路径。
- 运行摘要：提交记录改为按规范化目标路径分别保存（`commits`），临时 hosts 的提交不会
  覆盖系统 hosts 的“最近提交”，之后在系统 hosts 上跑 DryRun 也不会把它抹掉；
  提交时间改用事务锁内记录的 `committedAt`（由写入/回滚返回），不再用整次运行结束时间，
  避免“先提交、后结束”的运行把更晚的提交显示成最新。旧格式的 `lastCommit` 会自动迁移。
- 回滚：同一秒内发生两次提交时，备份文件名里的 GUID 是随机的，原来按文件名排序可能选到
  较早的事务而拒绝回滚。现在优先按 manifest 的 `createdAt` 排序，缺该字段的备份退回
  文件名里的时间（不再统一当成最小值），新备份文件名也带毫秒；新增两组回归测试。
- 菜单：首次打开仍按状态定位（无域名→导入，有域名→DryRun）；执行动作或从子菜单返回后，
  默认焦点落到「0 退出」，避免连续按 Enter 重复启动 DryRun/写入。编号不变，按 8 仍可直达。

## 0.5.4 - 2026-11-01

### Fixed

- 回滚：自动选择跳过缺 `hostsPath`/`preHash` 的备份，优先最新**已完成**事务；覆盖检查
  改用最新成功提交的 `postHash`，`-RollbackFrom` 的历史恢复不再被误判为“被外部修改”；
  `-Force` 只绕过覆盖检查，不绕过备份完整性/目标校验；当前内容等于备份时无变化成功；
  未完成事务在无法确认当前状态时要求 `-Force`。
- 复核：不再沿用首次的 `better-class` / `baseline-no-ttfb` 理由绕过比较；复测后重新比较
  类别，类别打平则回到百分比与毫秒门槛。

### Added

- `last-run.json` 运行摘要：记录最近运行（模式、hosts 目标、runId、退出码、计数）和
  最近一次实际提交；独立的短时互斥锁 + 原子写入，失败不影响退出码。报告头部同步写入
  runId、模式、退出码和结果摘要；摘要缺失时只显示报告时间，不推断提交时间。
- 菜单：首次使用提示、两行状态（上次运行 / 最近提交）、按域名数量选择默认焦点、
  任务子菜单显示已注册任务、覆盖任务前确认、AutoApply 卸载提权、提权窗口退出码回传、
  查看报告先显示摘要。
- 错误提示补充下一步操作（UAC 取消、TUN、hosts 冲突、端点不可用）。

## 0.5.3 - 2026-11-01

### Fixed

- hosts 的 `OriginalHash` 改为直接由已读到的字节计算，避免读取后文件被改时提交检查误判。
- 回滚与写入共用全局互斥锁；恢复前校验备份 SHA256 与 manifest 的 `preHash`，恢复后读回校验；
  `-BackupPath` 也会检查当前 hosts 的 `postHash`；缺 `hostsPath`/`preHash` 的 manifest
  不再参与自动回滚，无 manifest 的旧备份只允许从 legacy 目录恢复。
- 普通权限点「正式写入」时参数为空，不会再打开另一个菜单：提权改为显式 `-Elevated` 开关。
- 去掉 `SHA256.HashData` / `Convert.ToHexString`，兼容声明的 PowerShell 7.0。
- HEAD 403/503 的诊断 GET 失败或拿到空响应时，该 IP 判为 `unverified`（不可用），
  避免漏过 1034 受限 IP。
- 切换复核同时比较类别：候选从 ok 退化为 waf 时不再切换。
- 带 BOM 的 hosts 写入后保留 BOM。
- CFST 安装器逐行校验 IPv4 CIDR（四段 ≤255、前缀 0–32），任一行非法即拒绝。
- Doctor 能正确解析带空格/引号的计划任务脚本路径。

## 0.5.2 - 2026-11-01

### Changed

- 主菜单重排：导入/查看域名、下载 CFST、定时任务放前面，Doctor / DryRun / 正式写入 / 回滚放后面；
  数字键 1–9 直达对应项，0 退出/返回。
- TUI 配色：标题青色加粗；状态里的数字和「已安装」绿色，`0 个`/未安装黄色，分隔符暗灰；
  每项前面显示序号，选中项是青色背景黑字；底部快捷键提示暗灰。
- 提权窗口不再停在裸 PowerShell 提示符：执行完提示「按 Enter 关闭此窗口」，回车后自动关闭；
  主窗口提示请在新窗口查看进度。
- `Start.bat`：winget 安装后重新检查 `%ProgramFiles%\PowerShell\7`（MSI 会装到这里）；
  缺少 `Menu.ps1` 时提示「请先完整解压」；提示语改为中文（UTF-8 无 BOM）。

## 0.5.1 - 2026-10-31

### Changed

- 菜单改为上下箭头选择的 TUI：`↑`/`↓` 移动、`Enter` 确认、`Esc` 返回；选中行反显。
  菜单就地重绘，选定后先擦掉菜单块再执行动作，输出从干净的位置开始，不再被菜单覆盖。
- 输出/输入被重定向、或终端不支持 VT 时自动退回编号输入；也可用
  `CFO_PLAIN_MENU=1` 强制编号模式。
- 修复菜单里的子进程输出被当成函数返回值捕获、导致整块输出延迟到结束才出现、且没有
  换行的问题（改用 `Start-Process -NoNewWindow`，输出实时直连控制台，子进程的进度动画
  也恢复）。
- 每次进入菜单先清屏并清掉回滚记录（`ESC[2J`/`ESC[3J`），旧输出不会堆在菜单上方；
  Doctor 检查期间显示计时转轮，报告仍在最后统一打印。
- 「打开 README」改用记事本，避免第三方编辑器在控制台留下初始化输出；
  「查看上次报告」会先显示报告的生成时间。

## 0.5.0 - 2026-10-31

### Added

- 双击启动：`Start.bat` 自动查找 PowerShell 7（PATH / WindowsApps / Program Files），
  缺失时可用 winget 安装；随后进入 `Menu.ps1`，可运行 Doctor、导入或手动编辑域名、
  查看域名、DryRun、正式写入、回滚、下载 CFST、定时任务、查看报告。
- `Install-Cfst.ps1`：从官方 GitHub Release 下载 `cfst.exe` + `ip.txt` 到 `cfst\`。
  支持直连、WinINET 系统代理、本地 zip；逐项校验 zip 结构与内容；CFST 本体仍不打包
  （GPL-3.0，仅运行时由用户下载）。
- 菜单「查看域名」：同时显示 `domains.txt` 和 hosts 托管区块，以及只在一边的差集。
- 菜单「手动编辑 domains.txt」：记事本编辑后自动校验条数和非法行。
- CFST 版本的解析抽成 `lib\Probe.ps1` 的 `ConvertFrom-CfstHelpText` / `Get-CfstVersion`，
  Doctor 复用。

### Changed

- 发布包新增 `Start.bat`、`Menu.ps1`、`Install-Cfst.ps1`、`lib\Menu.ps1`、
  `lib\CfstInstaller.ps1`；`.gitattributes` 固定 `.bat` 为 CRLF。
- 发布说明从 “No installer” 改为“解压后双击 `Start.bat`，或继续用命令行”。

## 0.4.1 - 2026-10-31

### Changed

- 发布包里已经建好 `cfst\` 目录，并附一份 `PUT-CFST-HERE.txt` 说明要放 `cfst.exe` 和
  `ip.txt`。仍然不包含 CFST 本体（GPL-3.0）。
- `.gitignore` 的 `cfst/` 改为 `cfst/*` 加白名单，只有说明文件入库，二进制照旧忽略。
- 去除 `Write-Progress` 进度条（旧控制台会在右侧留下括号/方块残影），改为步骤化输出：
  每个大步骤一行 `[n/6] 步骤名 · 预计时间`（青色），结束打印实际用时；底部一行转轮动画
  （`| / - \`），只显示进度数字，步骤名不再重复。整行擦除优先用 ANSI `ESC[2K`，
  不受中文字宽影响。输出被重定向（计划任务、管道）时自动禁用动画，探测进度仍按批写进报告。
- 步骤内部文字改成灰/白，青色只留给步骤标题；代理/旁路/网卡改成「标题 + 说明」两行结构，
  去掉了「说明：」前缀；所有说明、列表、结果行都左对齐（不再缩进），表格标题与表格之间
  不再空行，「完成」行也去掉缩进。
- 测速端点预检失败时重试一次，避免一次瞬时超时让整轮提前中止。
- 开头一行改为 `Cloudflare-Hosts-Optimizer <版本> · <模式> · N 个域名`，贴日志时能直接看出
  跑的是哪一版、DryRun 还是写入；结束前多一行结果汇总
  （`结果：更新 3 · 保留 12 · 沿用 DNS 2 · 用时 3 分 20 秒`）。
- 决策表与逐站结果行的原因/动作改成中文（`未达阈值`、`复核确认`、`保留（未验证）` 等），
  `plan.json` 里仍保留原始代码。
- CFST 这种没有细粒度进度的阶段，转轮显示已用时间（`| 1:32`）；吞吐两行分别加
  「初测：」「决赛：」前缀。
- 修复动画与 CFST/吞吐状态行重叠：`lib/Probe.ps1` 里直接 `Write-Host` 的几行改为先擦掉
  动画行再输出。

## 0.4.0 - 2026-10-31

### Added

- `-Doctor`：只读自检。检查 PowerShell/curl、当前是否管理员、hosts 结构与编码、域名文件、
  CFST 与 `ip.txt` 的覆盖差异、探测/测速端点、代理与 TUN、备份目录、机房缓存和已注册的
  计划任务；有失败项时退出码为 1。不写 hosts、不需要管理员，只打 Cloudflare 公共端点。
- `-InstallTask` / `-UninstallTask`：一条命令注册/删除计划任务。默认
  `-TaskMode DryRun`（只生成报告、不需要管理员）；`-TaskMode AutoApply` 自动写入 hosts，
  注册和使用都需要管理员。任务显式允许电池运行、错过补跑，超时 2 小时。
- `-ProbeUrl`：延迟扫描和机房探测使用的 `cdn-cgi/trace` 地址可替换
  （默认仍是 `speed.cloudflare.com`）。只接受 https 域名、443 端口。
- 启动预检：先确认探测端点和测速端点可用，失败时立即中止并给出提示，不再扫描几分钟后
  才报「没有候选通过吞吐初测」。

### Changed

- 默认探测端点不可用时自动回退到 `https://cloudflare.com/cdn-cgi/trace` 并告警；
  显式指定 `-ProbeUrl` 时不回退，避免静默换掉用户的选择。
- 新增参数都有默认值，现有命令的行为不变。

### Fixed

- `-Doctor` 会把 CFST 的 `ip.txt` 与内置网段做 /24 覆盖比较，指出
  `ip.txt` 不含 172.68–172.71（只有内置扫描覆盖）、并额外包含 104.28.0.0/14
  （需要 `-ExperimentalRanges`）。

## 0.3.10 - 2026-10-31

### Changed

- 代理/网卡提示更准确：`--noproxy` 和 CFST 清空环境变量只绕过 HTTP 代理，不再写成
  「强制直连」；TUN/WFP/PAC 无法这样绕过，说明后才中止。
- 旁路报警区分开：浏览器等 WinINET 程序可能走代理，与本工具的探测/测速无关；
  开着代理时这些程序可能不用 hosts 里的映射。
- 未检测到 TUN 时改为「只说明没有已知 TUN，不排除 WFP/透明代理」。

## 0.3.9 - 2026-10-31

### Changed (breaking)

- 项目更名为 **Cloudflare-Hosts-Optimizer**：仓库、主脚本（`Cloudflare-Hosts-Optimizer.ps1`）、
  发布包、文档和所有内部标识都改了名，不保留旧名称兼容。
- hosts 托管标记改为 `# >>> Cloudflare-Hosts-Optimizer BEGIN ... >>>` /
  `# <<< Cloudflare-Hosts-Optimizer END <<<`；旧条目前缀改为 `# [Cloudflare-Hosts-Optimizer] `。
- 全局互斥锁改为 `Global\Cloudflare-Hosts-Optimizer`；备份目录改为
  `%ProgramData%\Cloudflare-Hosts-Optimizer\backup`；机房缓存改为
  `%LOCALAPPDATA%\Cloudflare-Hosts-Optimizer\colo-cache.json`。
- **从 0.3.8 升级**：新版本不认识旧标记。把 hosts 托管区块的 BEGIN/END 两行里的
  `pt-cf-optimize` 改成 `Cloudflare-Hosts-Optimizer`（区块里的映射不动），或者删掉整个
  区块让新版本重建；之后只运行新版本。旧的备份目录和缓存目录可以删除。

### Fixed

- 发布 zip 现在带顶层 `Cloudflare-Hosts-Optimizer/` 目录，解压不再是一堆散文件；
  `Package-Release.ps1` 会在打包后校验 zip 结构。

### Changed

- 发布包不再包含 `.github/`、`tests/`、`scripts/`、`CONTRIBUTING.md`、`docs/releasing.md`
  （`.gitattributes` 的 `export-ignore`）；GitHub 自动生成的 Source code 包同样少这些文件。
- 安装提示写清解压后要进入内层文件夹再运行。

## 0.3.8 - 2026-10-29

### Fixed

- 机房缓存把只出现 1 次的稀有区域（例如 256 个候选里唯一的 FRA）也写进缓存，
  导致覆盖检查永远不满足、每次都退回全量探测，缓存实际上不生效。现在只缓存抽样中
  出现 ≥2 次的区域，最多 6 个。
- 实测：修复后第二次运行探测 96/256 即提前结束（165s，全量为 485s）。

## 0.3.7 - 2026-10-29

### Added

- 机房缓存（`-NoColoCache` / `-ColoCachePath` / `-ColoCacheMaxAgeDays`，默认 14 天）：
  缓存上次观察到的落地区域，探测覆盖后提前结束，重复运行从几分钟降到约 1 分钟；
  缓存过期、损坏或区域不再出现时自动退回全量探测。
- `-Rollback` 支持 `-RollbackFrom <hosts-*.bak>`：最近一次备份已经写坏时，可以退回到
  更早的备份；按 manifest 校验目标 hosts，缺少 manifest 或目标不符直接拒绝。
- tag 触发的发布 workflow（`.github/workflows/release.yml`）：推送 `v*` tag 后自动
  校验版本、跑测试、打包并创建 Release（zip + SHA256）；发布说明取 CHANGELOG 对应小节。

### Changed

- `docs/releasing.md` 更新为自动化流程，保留手动发布作为回退。
- `docs/parameters.md`、`docs/how-it-works.md` 补充新参数和缓存行为。

## 0.3.6 - 2026-10-29

### Changed

- 定时运行文档增加方案 C（自动写入 hosts）和风险说明，并补充“代码怎么运行”、
  `pwsh.exe` 路径排查；方案 A 不再只有代码片段。
- README 把自动化/定时运行入口移到快速开始末尾；FAQ 增加“1–2 周不重跑会不会更慢”。
- `actions/checkout` 升级到 v7.0.1（Dependabot PR #1）。

## 0.3.5 - 2026-10-29

### Added

- `-Plan` / `-PlanPath`：不修改 hosts，输出机器可读的 JSON 计划（决策、写入计划、告警），
  便于面板、脚本和定时任务消费。
- 发布工具：`scripts/Package-Release.ps1` 生成只含 git 跟踪文件的 zip + SHA256；
  发布流程见 `docs/releasing.md`。
- 英文 README（`README.en.md`）、`SECURITY.md`、`CONTRIBUTING.md`、
  issue/PR 模板、Dependabot。
- 定时运行示例 `docs/scheduling.md`（非管理员 DryRun + 人工确认）。
- 主流程纯函数 `Get-DomainAction`、`Resolve-ConfirmedDecision`、`New-PlanDocument`
  及 10 项测试（共 96 项）。

### Changed

- CI 的 `actions/checkout` 固定到 v5.1.0 的 commit SHA，并启用 Dependabot 每周检查。
- README 增加发布包下载、`-Plan` 和贡献/安全入口。

## 0.3.4 - 2026-10-29

### Changed

- 机房探测改为每 32 个分批回调：控制台显示“已探测 x/256”和进度条，
  不再出现几分钟没有任何输出、看起来像卡死的情况。
- 系统代理提示明确说明探测/测速强制直连（`--noproxy '*'`、CFST 清空代理环境变量），
  避免误解为走了 Clash。
- README 增加各阶段预计耗时、总时长和缩短时间的参数；FAQ 补充机房探测等待时间和
  代理提示的说明。
- README 重构为“快速上手”结构：运行效果示例、域名准备、检查并合并、安全边界、
  CFST 对比和常用参数放在前面；完整参数、导入细节、hosts 规则移入 `docs/`。

## 0.3.3 - 2026-10-29

按本地 review 修复边界问题，并让报告与文档和实际行为一致。

### Fixed

- `release` / 删除托管条目时，若 hosts 区块外仍有该域名的旧条目（被注释的原条目会恢复，
  用户手工行会保留），运行结束会告警；文档不再承诺一定“交还 DNS”。
- `Resolve-SwitchConfirmation` 接受 `baseline-failed`，避免边界情况下参数校验中止整次运行。
- `-DropUnreachable` 不再删除基线验证可用的映射；报告与日志显示实际保留的 IP。
- 报告新增 `BestTTFB`；复核中位数同时回写基线和候选，修复
  `BaseTTFB` / `ChosenTTFB` / `ImprovePct` 对不上的问题。
- 绝对毫秒门槛并入 `Select-DomainIp`，必然被 30ms 门槛拒绝的组合不再多花 2 次复核 HEAD。
- `-SpeedTestUrl` 在扫描前校验，参数写错不用等几分钟才失败。
- 缺少 `NetAdapter` 模块时跳过 TUN 检测，而不是抛 `CommandNotFoundException` 中止。
- ProxyOverride 匹配支持 `.example.com` 和 `example.com:443` 这类非标准写法。
- 决策表 TTFB 保留 3 位小数，避免 184ms 显示成 180ms（仅显示，判定仍用原始值）。

### Changed

- 切换前复核明确为每域名每 IP 最多 2 次 HEAD，规则与文档同步；请求预算最坏值修正为 11。
- `curl -w` 字段清单与解析器共用一份定义，避免两边索引漂移。
- 补上 `-NoCfst` 的帮助文本。

### Added

- `Find-Cfst`、`Test-BypassStrict` 迁入 `lib/Probe.ps1`，补目录解析、复核
  `baseline-failed`、健康基线保留、毫秒门槛和 release 告警的测试（共 86 项）。

## 0.3.2 - 2026-10-29

修复测量口径与切换前复核（外部 review 的 P1）；DNS 回退不再写死 IP。

### Fixed

- 所有 TTFB/连接时间扣除 `time_namelookup`：候选走 `--resolve`、基线走系统解析，
  统一口径后门槛不再被 DNS 时间吃掉。
- 切换前复核只比较"基线与选中的候选"：不再复核后在全部候选里重选
  （避免未复核的 IP 因噪声胜出）；候选复测失败/受限则不切换。
- 复核从"仅阈值附近"改为"准备切换就复核"（基线可用时）。
- 新增 `-MinImprovementMs`（默认 30）：百分比和绝对毫秒门槛都满足才切换；
  替换不再需要的 `-ConfirmThresholdPct`。
- 1034 回退胜出的是 DNS 记录时，动作改为**交还 DNS**（删除托管条目），
  不再把临时 IP 写进 hosts。
- `-CfstPath` 支持传目录（自动找 `cfst.exe`），不再"找到"目录后静默回退。
- 帮助文本修正旧映射语义，补全缺失的参数说明。

### Added

- `ConvertFrom-CurlWriteOut`、`Resolve-SwitchConfirmation` 纯函数与 10 项测试（共 77 项）。

## 0.3.1 - 2026-10-29

按外部 review 收敛可靠性：不再因一次失败删除旧映射，备份按目标隔离，
请求预算与文档一致。

### Fixed

- 旧映射只在明确 `1034/1003` 时自动丢弃；连接失败默认保留并告警；
  新增 `-DropUnreachable` 显式删除。
- 备份按 hosts 目标隔离（非系统 hosts 使用 `targets\<hash>` 子目录），
  回滚校验 manifest 的 `hostsPath`，避免沙箱备份恢复到系统 hosts。
- 403/503 诊断 GET 加 `--max-filesize 65536`，只读前 16KB；文档同步请求预算。
- DNS 回退显式 `-NoHostsFile`；只接受 IPv4 且在允许的 CF 网段内。
- `-RefineTop` 范围改为 1–16（0 不再静默禁用新候选）。
- `-Version` 提前到加载 lib 之前；显式 `-CfstPath` 不存在直接报错。
- 冲突 preflight 提前到扫描前；`Invoke-Main` 不再用返回值当退出码。
- 基线失败时不再跳过同 IP 候选；`-TopN` 额外 IP 需同类且 TTFB ≤ 主 IP 的 1.5 倍。
- 报告增加 `BaseState`；基线不可用时 `BaseTTFB` 留空，避免“变慢”误读。

### Added

- `-BackfillCandidates`（默认 1）、`-MaxDomainProbes`（默认 6）、
  `-VerifyTimeoutSec`（默认 5）、`-ConfirmThresholdPct`（默认 5）。
- 逐域名有限补位：前 K 个都不可用时补测。
- 改善接近 15% 阈值时，基线与最佳候选各复核一次。
- 导入器拒绝重复 `metadata.json` 和 >8MB 的解压内容。
- 测试扩展到 67 项。

## 0.3.0 - 2026-10-29

逐域名选择 + 基线对比。

### Added

- 全局决赛只取前 K 个候选（`-CandidatesPerDomain`，默认 3），每个域名独立测试。
- 基线对比：以当前 hosts/DNS 路径为基线；只有候选快 ≥ `-MinImprovementPct`
  （默认 15%），或基线失败/类别更差时才切换；否则保留基线。
- 决策表：基线 IP/TTFB、选中 IP/TTFB、改善百分比、原因、Action（update/keep/dns/drop）。
- 旧映射优先于 DNS 回退；受限时 DNS A 记录最多测 2 条。
- `Select-DomainIp` 纯函数与 7 项单元测试（共 60 项）。

### Changed

- `-TopN` 现在表示切换后每个域名最多写入的 IP 数；未切换时保留基线。
- 逐域名请求预算：典型约 5 次、最坏约 8 次 HEAD/域名（仍不登录、不带 Cookie）。

## 0.2.1 - 2026-10-29

修复 Cloudflare Error 1034（Edge IP Restricted）导致的整站不可用。

### Fixed

- 403/503 不再一律当作 WAF：会取一小段响应体，识别 `error code: 1034` / `1003`
  （Edge IP Restricted / Direct IP access not allowed），判定为 `restricted` 并拒绝写入。
- 受限时回退到该域名自己的 DNS A 记录（最多 2 条，6 秒超时）；仍不可用才跳过。
- 旧映射校验：上一次写坏的 IP（1034 或连接失败）会被丢弃，不会因为"验证失败保留旧映射"
  而继续保留。可用的旧映射优先于 DNS 回退。
- 收紧超时：吞吐初测 20 秒、决赛 15 秒、域名验证 8 秒、DNS 回退 6 秒；
  避免慢速/无响应 IP 把一次运行拖到十几分钟。
- 新增 `Get-CfErrorClass` 测试与 `InvalidPreviousDomains` 测试；共 53 项。

## 0.2.0 - 2026-10-29

安全修复（P0）与域名导入。

### Fixed

- hosts 标记缺失 END、重复、嵌套、孤立 END 时直接拒绝，不再丢弃文件后半部分。
- 多别名行、已有 IPv6 映射、其他工具的托管区块（如 S302）→ 中止并报告行号。
- 编码只接受 ASCII / UTF-8（含 BOM）；UTF-16、GBK/ANSI 直接拒绝，避免损坏原文件。
- 增量更新：验证失败的域名保留上一次映射；`-Prune` 才删除；全部失败且无历史映射时不写。
- 吞吐样本必须满足退出码 0、HTTP 200/206、≥95% 字节数、remote_ip 匹配、无重定向。
- 决赛只使用决赛成绩（3×2MB 串行，有效样本 ≥2，真中位数）；失败 IP 不再保留初测高分。
- 域名验证接受 2xx/3xx/401/403，拒绝其他 4xx/429/5xx；403 标记为 WAF/受限。
- `-Rollback` 不再依赖 domains.txt。
- 备份按文件名选最近（不再依赖 LastWriteTime）；文件名加 GUID；附 JSON 清单（pre/post 哈希）。
- 写入改为互斥锁 + 提交前哈希检查 + 临时文件 + 原子替换 + 读回校验。
- `-DryRun` 不再写 `last-report.txt` 或 CFST 的 `result.csv`；报告需显式 `-ReportPath`。
- curl 统一 `-q`、`--noproxy '*'`、`--max-redirs 0`、`--proto '=https'`；优先使用 System32 的 curl.exe。
- CFST 输出写到临时目录，数字用 InvariantCulture 解析，并校验 IP 属于允许网段。
- 默认只扫描 Cloudflare 官方 IPv4 段；`104.28.0.0/14` 改为 `-ExperimentalRanges`。
- 机房分层抽样先按 TTFB 排序，组内也排序；预筛池从 64 扩到 256。
- TUN 检测结果生效；代理措辞改为"未发现已知信号"，不再断言已证明直连。
- 新增域名/测速地址校验；`ipconfig /flushdns` 检查退出码。
- 退出码：0 成功；2 无域名/参数错误；3 扫描失败；4 写入失败；5 回滚失败。

### Added

- `Import-Domains.ps1`：从 PT-Depiler 备份（`metadata.json` 的 `sites`/`siteHostMap`）、
  Windows 代理旁路、文本、剪贴板导入域名；只输出主机名，不读 cookies/userInfo，不访问网络。
- `-HostsPath`、`-Prune`、`-CheckResolved`、`-Force`、`-ExperimentalRanges`、`-ReportPath`。
- 默认 `-TopN 1`；文档明确 hosts 不是故障转移配置。
- 离线测试扩展到 49 项，覆盖编码、标记、冲突、增量、吞吐、备份、回滚、导入、CIDR、分层抽样。

## 0.1.0 - 2026-10-28

首个版本。

- 使用 CloudflareSpeedTest 做全量延迟/丢包筛选（仅 `-dd`，不使用其下载测速）。
- 独立的吞吐测速：默认请求 `speed.cloudflare.com/__down`，支持 `-SpeedTestUrl` 自定义。
- 按落地机房分层抽样，避免纯延迟排序把候选全部选成 HKG。
- 逐域名 HEAD 验证，并按真实 TTFB 排序；验证失败的域名保持原样。
- 非破坏式 hosts 管理：标记区块、注释旧条目、幂等、备份、`-Rollback`。
- 代理旁路与 TUN 网卡检查，避免测速走代理。
- 无 CFST 时可回退到内置 PowerShell 扫描（`-NoCfst`）。
- Windows 10/11 + PowerShell 7 + curl.exe。

