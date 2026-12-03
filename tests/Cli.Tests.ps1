#Requires -Version 7.0
<#
    真实入口（子进程）的安全回归：输出路径碰撞与凭据脱敏。

    使用临时源码副本与 hosts。覆盖扫描的用例替换网络调用，全部离线。
#>
BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    . (Join-Path $script:RepoRoot 'lib\Safety.ps1')
    . (Join-Path $script:RepoRoot 'lib\HostsFile.ps1')
    # 在临时目录里放一份源码副本再运行：脚本的 Root 取自身 PSScriptRoot，
    # 直接跑真实仓库会让失败运行（退出码 2）覆盖用户真实的 last-run.json。
    $script:SandboxRoot = Join-Path $TestDrive 'cli-repo'
    New-Item -ItemType Directory -Path $script:SandboxRoot -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'Cloudflare-Hosts-Optimizer.ps1') -Destination $script:SandboxRoot
    Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'Import-Domains.ps1') -Destination $script:SandboxRoot
    Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'lib') -Destination (Join-Path $script:SandboxRoot 'lib') -Recurse
    $script:Main = Join-Path $script:SandboxRoot 'Cloudflare-Hosts-Optimizer.ps1'
    $script:ImportScript = Join-Path $script:SandboxRoot 'Import-Domains.ps1'
    $script:Pwsh = (Get-Process -Id $PID).Path
    if (-not $script:Pwsh) { $script:Pwsh = (Get-Command pwsh).Source }

    function Invoke-Cli {
        param(
            [string[]]$Arguments,
            [string]$WorkingDirectory = $TestDrive,
            [string]$Script = $script:Main
        )
        $old = Get-Location
        Push-Location $WorkingDirectory
        try {
            $output = & $script:Pwsh -NoProfile -ExecutionPolicy Bypass -File $Script @Arguments 2>&1 | Out-String
            $code = $LASTEXITCODE
        } finally {
            Pop-Location
        }
        return [pscustomobject]@{ ExitCode = $code; Output = $output }
    }

    function New-HostsFixture {
        param([string]$Name = 'hosts', [string]$Content = "127.0.0.1 localhost`r`n")
        $p = Join-Path $TestDrive $Name
        [IO.File]::WriteAllText($p, $Content)
        return $p
    }
}

Describe 'F01 输出路径与 hosts 碰撞' {
    It '报告与 hosts 是同一路径时拒绝，且 hosts 字节不变' {
        $h = New-HostsFixture
        $before = [IO.File]::ReadAllBytes($h)
        $r = Invoke-Cli -Arguments @('-DryRun', '-Rollback', '-HostsPath', $h, '-ReportPath', $h)
        $r.ExitCode | Should -Be 2
        [Convert]::ToBase64String([IO.File]::ReadAllBytes($h)) | Should -Be ([Convert]::ToBase64String($before))
    }

    It '相对路径指向同一文件时拒绝' {
        Push-Location $TestDrive
        try {
            $null = New-HostsFixture -Name 'h'
            $r = Invoke-Cli -Arguments @('-DryRun', '-Rollback', '-HostsPath', 'h', '-ReportPath', '.\h') -WorkingDirectory $TestDrive
            $r.ExitCode | Should -Be 2
            (Get-Content -LiteralPath (Join-Path $TestDrive 'h') -Raw) | Should -Match 'localhost'
        } finally { Pop-Location }
    }

    It '大小写不同但同一文件时拒绝' {
        $h = New-HostsFixture -Name 'HostsFile'
        $upper = (Join-Path $TestDrive 'HOSTSFILE')
        $r = Invoke-Cli -Arguments @('-DryRun', '-Rollback', '-HostsPath', $h, '-ReportPath', $upper)
        $r.ExitCode | Should -Be 2
    }

    It '硬链接指向 hosts 时拒绝' {
        $h = New-HostsFixture -Name 'real-hosts'
        $link = Join-Path $TestDrive 'alias-hosts'
        New-Item -ItemType HardLink -Path $link -Target $h | Out-Null
        $r = Invoke-Cli -Arguments @('-DryRun', '-Rollback', '-HostsPath', $h, '-ReportPath', $link)
        $r.ExitCode | Should -Be 2
        (Get-Content -LiteralPath $h -Raw) | Should -Match 'localhost'
    }

    It '计划文件与 hosts 碰撞时拒绝' {
        $h = New-HostsFixture
        $r = Invoke-Cli -Arguments @('-Plan', '-PlanPath', $h, '-HostsPath', $h, '-Domains', 'example.com')
        $r.ExitCode | Should -Be 2
        (Get-Content -LiteralPath $h -Raw) | Should -Match 'localhost'
    }

    It '报告与域名文件碰撞时拒绝，域名文件不变' {
        $hosts = New-HostsFixture
        $domains = Join-Path $TestDrive 'domains.txt'
        Set-Content -LiteralPath $domains -Value 'example.com' -Encoding utf8
        $r = Invoke-Cli -Arguments @('-DryRun', '-HostsPath', $hosts, '-DomainsFile', $domains, '-ReportPath', $domains)
        $r.ExitCode | Should -Be 2
        (Get-Content -LiteralPath $domains -Raw) | Should -Match 'example\.com'
        (Get-Content -LiteralPath $domains -Raw) | Should -Not -Match 'Cloudflare-Hosts-Optimizer'
    }
}

Describe 'F04 凭据不进入输出' {
    It '-Domains 里的假 passkey 不出现在控制台或报告里' {
        $report = Join-Path $TestDrive 'report.txt'
        $r = Invoke-Cli -Arguments @(
            '-DryRun',
            '-Domains', 'https://example.com/announce.php?passkey=FAKE_AUDIT_TOKEN',
            '-ReportPath', $report
        )
        $r.ExitCode | Should -Be 2
        $r.Output | Should -Not -Match 'FAKE_AUDIT_TOKEN'
        (Get-Content -LiteralPath $report -Raw) | Should -Not -Match 'FAKE_AUDIT_TOKEN'
        (Get-Content -LiteralPath $report -Raw) | Should -Match 'https://example\.com'
    }

    It 'domains.txt 里的假 passkey 只报告行号和脱敏预览' {
        $hosts = New-HostsFixture
        $domains = Join-Path $TestDrive 'domains-bad.txt'
        Set-Content -LiteralPath $domains -Encoding utf8 -Value @(
            'example.com',
            'https://tracker.example.com/announce.php?passkey=FAKE_AUDIT_TOKEN'
        )
        $report = Join-Path $TestDrive 'report-bad.txt'
        $r = Invoke-Cli -Arguments @('-DryRun', '-HostsPath', $hosts, '-DomainsFile', $domains, '-ReportPath', $report)
        $r.ExitCode | Should -Be 2
        $r.Output | Should -Not -Match 'FAKE_AUDIT_TOKEN'
        $text = Get-Content -LiteralPath $report -Raw
        $text | Should -Not -Match 'FAKE_AUDIT_TOKEN'
        $text | Should -Match '第 2 行'
        $text | Should -Match 'https://tracker\.example\.com'
    }
}

Describe 'F02 卸载任务拒绝通配符' {
    It 'TaskName 为 * 时在删除任何任务前退出' {
        $r = Invoke-Cli -Arguments @('-UninstallTask', '-TaskName', '*')
        $r.ExitCode | Should -Be 2
        $r.Output | Should -Match '任务名无效'
    }

    It 'TaskName 为 ? 时退出' {
        $r = Invoke-Cli -Arguments @('-UninstallTask', '-TaskName', '?')
        $r.ExitCode | Should -Be 2
    }
}

Describe '入口参数互斥仍然有效' {
    It '-AllowUntrustedBackup 不能单独使用' {
        $r = Invoke-Cli -Arguments @('-DryRun', '-AllowUntrustedBackup')
        $r.ExitCode | Should -Be 2
        $r.Output | Should -Match 'AllowUntrustedBackup'
    }
}

Describe 'C07 输出互相相等' {
    It 'PlanPath 与 ReportPath 相同会在入口拒绝，文件保持原样' {
        $shared = Join-Path $TestDrive 'shared-plan-report.json'
        Set-Content -LiteralPath $shared -Value 'ORIGINAL_PLAN' -Encoding utf8
        $hosts = New-HostsFixture -Name 'c07-hosts'
        # 域名非法，确保不会走到网络阶段
        $r = Invoke-Cli -Arguments @('-Plan', '-PlanPath', $shared, '-ReportPath', $shared,
            '-HostsPath', $hosts, '-Domains', 'not a domain')
        $r.ExitCode | Should -Be 2
        (Get-Content -LiteralPath $shared -Raw) | Should -Match 'ORIGINAL_PLAN'
    }
}

Describe 'C06 不可信来源开关' {
    It '缺少 -RollbackFrom 时退出码 2' {
        $r = Invoke-Cli -Arguments @('-Rollback', '-AllowUntrustedBackup')
        $r.ExitCode | Should -Be 2
        $r.Output | Should -Match 'AllowUntrustedBackup'
    }
}

Describe 'C09 CLI 测试隔离' {
    It '不写真实仓库的 last-run.json' {
        $real = Join-Path $script:RepoRoot 'last-run.json'
        $before = if (Test-Path -LiteralPath $real) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($real)) } else { $null }
        $h = New-HostsFixture -Name 'c09-hosts'
        $report = Join-Path $TestDrive 'c09-report.txt'
        $null = Invoke-Cli -Arguments @('-DryRun', '-Rollback', '-HostsPath', $h, '-ReportPath', $report)
        $after = if (Test-Path -LiteralPath $real) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($real)) } else { $null }
        $after | Should -Be $before
    }
}

Describe 'C15 自动回滚异常时的清单保护' {
    It '回滚因覆盖保护失败时，报告不会覆盖备份清单' {
        $h = New-HostsFixture -Name 'c15-hosts'
        $hX = Get-Sha256Hex -Bytes ([IO.File]::ReadAllBytes($h))
        $plan = Get-HostsBackupPlan -HostsPath $h -FallbackRoot $script:SandboxRoot
        $dir = @($plan.Dirs | Select-Object -First 1).Dir
        New-Item -ItemType Directory -Force -Path $dir | Out-Null

        $bak = Join-Path $dir 'hosts-20260101-000001-aaaaaaaa.bak'
        # 备份内容与当前 hosts 不同，且 postHash 对不上：回滚会走到覆盖保护并抛错
        [IO.File]::WriteAllText($bak, "127.0.0.1 localhost`r`n203.0.113.99 old.example`r`n")
        $hW = Get-Sha256Hex -Bytes ([IO.File]::ReadAllBytes($bak))
        @{
            createdAt = '2026-01-01T00:00:01.0000000+08:00'; hostsPath = $h
            preHash = $hW; intendedHash = $hX; postHash = ('c' * 64); state = 'committed'
            committedAt = '2026-01-01T00:00:02.0000000+08:00'
        } | ConvertTo-Json | Set-Content -LiteralPath "$bak.json" -Encoding utf8

        $bakBefore = [Convert]::ToBase64String([IO.File]::ReadAllBytes($bak))
        $jsonBefore = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$bak.json"))
        # postHash 与当前 hosts 不一致：回滚会被覆盖保护拒绝（退出码 1），
        # 此时报告不能把清单覆盖掉
        $r = Invoke-Cli -Arguments @('-Rollback', '-HostsPath', $h, '-ReportPath', "$bak.json")
        $r.ExitCode | Should -Be 1
        [Convert]::ToBase64String([IO.File]::ReadAllBytes($bak)) | Should -Be $bakBefore
        [Convert]::ToBase64String([IO.File]::ReadAllBytes("$bak.json")) | Should -Be $jsonBefore
    }

    It '显式指定旧备份时无 -Force 拒绝，且报告不会覆盖最新清单' {
        $h = New-HostsFixture -Name 'c15b-hosts'
        $hX = Get-Sha256Hex -Bytes ([IO.File]::ReadAllBytes($h))
        $plan = Get-HostsBackupPlan -HostsPath $h -FallbackRoot $script:SandboxRoot
        $dir = @($plan.Dirs | Select-Object -First 1).Dir
        New-Item -ItemType Directory -Force -Path $dir | Out-Null

        # 旧备份 W：显式恢复源
        $oldBak = Join-Path $dir 'hosts-20260101-000001-aaaaaaaa.bak'
        [IO.File]::WriteAllText($oldBak, "127.0.0.1 localhost`r`n203.0.113.99 old.example`r`n")
        $hW = Get-Sha256Hex -Bytes ([IO.File]::ReadAllBytes($oldBak))
        @{
            createdAt = '2026-01-01T00:00:01.0000000+08:00'; hostsPath = $h
            preHash = $hW; intendedHash = $hX; postHash = ('d' * 64); state = 'committed'
            committedAt = '2026-01-01T00:00:02.0000000+08:00'
        } | ConvertTo-Json | Set-Content -LiteralPath "$oldBak.json" -Encoding utf8

        # 最新备份 N：提供覆盖保护哈希，与当前 hosts 不一致
        $newBak = Join-Path $dir 'hosts-20260102-000001-bbbbbbbb.bak'
        [IO.File]::WriteAllText($newBak, "127.0.0.1 localhost`r`n203.0.113.98 newer.example`r`n")
        $hN = Get-Sha256Hex -Bytes ([IO.File]::ReadAllBytes($newBak))
        @{
            createdAt = '2026-01-02T00:00:01.0000000+08:00'; hostsPath = $h
            preHash = $hN; intendedHash = $hX; postHash = ('e' * 64); state = 'committed'
            committedAt = '2026-01-02T00:00:02.0000000+08:00'
        } | ConvertTo-Json | Set-Content -LiteralPath "$newBak.json" -Encoding utf8

        $hostsBefore = [Convert]::ToBase64String([IO.File]::ReadAllBytes($h))
        $newJsonBefore = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$newBak.json"))
        $r = Invoke-Cli -Arguments @('-Rollback', '-RollbackFrom', $oldBak, '-HostsPath', $h,
            '-ReportPath', "$newBak.json")
        $r.ExitCode | Should -Be 1
        [Convert]::ToBase64String([IO.File]::ReadAllBytes($h)) | Should -Be $hostsBefore
        [Convert]::ToBase64String([IO.File]::ReadAllBytes("$newBak.json")) | Should -Be $newJsonBefore
    }
}

Describe '任务注册与 hosts 目标' {
    It '<Mode> 拒绝显式 -HostsPath' -ForEach @(@{Mode='DryRun'}, @{Mode='AutoApply'}) {
        $h = New-HostsFixture -Name 'task-target'
        $r = Invoke-Cli -Arguments @('-InstallTask', '-TaskMode', $Mode, '-HostsPath', $h,
            '-DomainsFile', (Join-Path $TestDrive 'missing-domains.txt'))
        $r.ExitCode | Should -Be 2
        $r.Output | Should -Match '计划任务只支持系统 hosts'
    }
}

Describe '离线扫描入口' {
    BeforeAll {
        $script:offlineRoot = Join-Path $TestDrive 'offline-run'
        Copy-Item -LiteralPath $script:SandboxRoot -Destination $script:offlineRoot -Recurse
        $script:offlineMain = Join-Path $script:offlineRoot 'Cloudflare-Hosts-Optimizer.ps1'
        # 仅修改本组的临时副本，端点、站点、网卡、DNS 都由固定响应驱动。
        Add-Content -LiteralPath (Join-Path $script:offlineRoot 'lib\RunSummary.ps1') -Value @'
function Get-NetAdapter {
    [CmdletBinding()] param()
    $stateFile = Join-Path $script:RepoRoot 'adapter.txt'
    if (Test-Path $stateFile) {
        if ((Get-Content $stateFile) -eq 'unknown') { Write-Error '模拟网卡查询失败' }
        else { [pscustomobject]@{ Name='test'; InterfaceDescription='Wintun'; Status='Up' } }
    }
}
function Get-CurlExe { 'offline-curl' }
function Resolve-ProbeEndpoint { [pscustomobject]@{ Ok=$true; Host='trace.example'; Url='https://trace.example/' } }
function Test-SpeedEndpoint { [pscustomobject]@{ Ok=$true } }
function Invoke-BuiltinLatencyScan { [pscustomobject]@{ IP='104.16.0.1'; Loss=0; Ttfb=0.2; Colo='SJC' } }
function Invoke-ThroughputTest { param($Candidates) foreach ($c in $Candidates) { [pscustomobject]@{ IP=$c.IP; Valid=3; SpeedMBps=2 } } }
function Resolve-DnsName { [pscustomobject]@{ Type='A'; IPAddress='104.16.0.3' } }
function Test-DomainIp {
    param($Domain, $Ip, $CurlExe, $MaxTime, [switch]$NoResolve)
    if ($NoResolve) { $Ip = '104.16.0.2' }
    $class = if ($Domain -eq 'working.example' -and $NoResolve) { 'bad' }
             elseif ($Domain -eq 'manual.example' -and $Ip -ne '104.16.0.3') { 'restricted' }
             else { 'ok' }
    [pscustomobject]@{ Ok=($class -eq 'ok'); RemoteIp=$Ip; Class=$class; Ttfb=0.2 }
}
'@
        $script:offlineHosts = New-HostsFixture -Name 'offline-hosts' -Content "104.16.0.2 manual.example`r`n"
        $domainFile = Join-Path $script:offlineRoot 'sites.txt'
        Set-Content $domainFile -Value @('manual.example', 'working.example')
        $script:offlineArgs = @('-HostsPath', $script:offlineHosts, '-DomainsFile', $domainFile,
            '-NoCfst', '-NoColoCache', '-VerifyDelayMs', '0')
        $script:adapterFile = Join-Path $script:offlineRoot 'adapter.txt'
    }

    It '<Mode> 模式在 <State> 时于端点预检前中止' -ForEach @(
        @{ Mode='写入'; State='unknown' }, @{ Mode='-DryRun'; State='unknown' },
        @{ Mode='-Plan'; State='unknown' }, @{ Mode='-Plan'; State='tun' }
    ) {
        Set-Content $script:adapterFile -Value $State
        $options = if ($Mode -eq '写入') { $script:offlineArgs } else { @($Mode) + $script:offlineArgs }
        $r = Invoke-Cli -Script $script:offlineMain -Arguments $options
        $r.ExitCode | Should -Be 3
        $r.Output | Should -Match '已在测速前中止'
        $r.Output | Should -Not -Match '探测端点：'
    }

    It 'DryRun 保留手工行，计划告警定位到行号，只拟写验证通过的 IP (<State>)' -ForEach @(
        @{ State='正常网卡' }, @{ State='强制继续' }
    ) {
        $plan = Join-Path $script:offlineRoot 'result.json'
        $options = @('-DryRun', '-PlanPath', $plan) + $script:offlineArgs
        if ($State -eq '强制继续') {
            Set-Content $script:adapterFile -Value 'unknown'
            $options += '-Force'
        } elseif (Test-Path $script:adapterFile) { Remove-Item -LiteralPath $script:adapterFile }
        $before = (Get-FileHash $script:offlineHosts).Hash
        $r = Invoke-Cli -Script $script:offlineMain -Arguments $options
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $json = Get-Content -Raw $plan | ConvertFrom-Json
        ($json.Decisions | Where-Object Domain -eq 'manual.example').Action | Should -Be 'release'
        $json.Warnings | Should -HaveCount 1
        $json.Warnings[0].Kind | Should -Be 'manual'
        $json.Warnings[0].Line | Should -Be 1
        $json.Warnings[0].IP | Should -Be '104.16.0.2'
        $r.Output | Should -Match 'manual.example 第 1 行'
        $json.Plan | Should -HaveCount 1
        $json.Plan[0].Domain | Should -Be 'working.example'
        $json.Plan[0].IP | Should -Be '104.16.0.1'
        (Get-FileHash $script:offlineHosts).Hash | Should -Be $before
    }
}

Describe 'C12 导入脚本的路径保护' {
    It '输出等于来源文件时拒绝，源文件不变' {
        $src = Join-Path $TestDrive 'c12-src.txt'
        [IO.File]::WriteAllText($src, "https://cf.example.net/`r`n")
        $before = [IO.File]::ReadAllText($src)
        $r = Invoke-Cli -Script $script:ImportScript `
            -Arguments @('-Source', 'Text', '-Path', $src, '-OutFile', $src)
        $r.ExitCode | Should -Be 2
        [IO.File]::ReadAllText($src) | Should -Be $before
    }

    It 'MergeTarget 指向系统 hosts 时拒绝' {
        $src = Join-Path $TestDrive 'c12-src2.txt'
        [IO.File]::WriteAllText($src, "https://cf.example.net/`r`n")
        $hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
        $r = Invoke-Cli -Script $script:ImportScript `
            -Arguments @('-Source', 'Text', '-Path', $src, '-Merge', '-MergeTarget', $hosts)
        $r.ExitCode | Should -Be 2
        $r.Output | Should -Match '系统 hosts'
    }
}
