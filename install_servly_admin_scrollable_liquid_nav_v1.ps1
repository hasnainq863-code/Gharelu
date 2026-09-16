param(
    [switch]$Apply
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$Root = "D:\servly"
$Relative = "lib\features\admin\presentation\screens\admin_console_screen.dart"
$Target = Join-Path $Root $Relative
$ExpectedHash = "1ABE1E4611072EFB07F392BAB03DD40BD390F57C06101F68312F0DDC18B7E0F7"
$BackupRoot = "D:\servly_external_backups"
$TestRelative = "test\features\admin\admin_console_navigation_design_test.dart"
$TestPath = Join-Path $Root $TestRelative

Write-Host ""
Write-Host "SERVLY - ADMIN CONSOLE SCROLLABLE LIQUID GLASS NAVIGATION" -ForegroundColor Cyan
Write-Host "Exact-source guarded. Header buttons and Admin behavior are outside scope." -ForegroundColor DarkGray
Write-Host ""

if (-not (Test-Path -LiteralPath $Target)) {
    throw "STOP: Target not found: $Target"
}

$currentHash = (Get-FileHash -LiteralPath $Target -Algorithm SHA256).Hash.ToUpperInvariant()
if ($currentHash -ne $ExpectedHash) {
    throw "STOP: admin_console_screen.dart changed after the exact audit. Expected $ExpectedHash, found $currentHash. Nothing was changed."
}

$rawBytes = [IO.File]::ReadAllBytes($Target)
$hasBom = (
    $rawBytes.Length -ge 3 -and
    $rawBytes[0] -eq 0xEF -and
    $rawBytes[1] -eq 0xBB -and
    $rawBytes[2] -eq 0xBF
)
$offset = if ($hasBom) { 3 } else { 0 }
$decoder = [Text.UTF8Encoding]::new($false, $true)
$current = $decoder.GetString($rawBytes, $offset, $rawBytes.Length - $offset)

$oldTabBar = @'
                      child: const TabBar(
                        isScrollable: false,
                        tabAlignment: TabAlignment.fill,
                        dividerColor: Colors.transparent,
                        indicatorColor: AppColors.customerPrimary,
                        indicatorWeight: 2.4,
                        indicatorSize: TabBarIndicatorSize.tab,
                        labelColor: AppColors.customerPrimary,
                        unselectedLabelColor: AppColors.customerTextSecondary,
                        labelPadding: EdgeInsets.symmetric(horizontal: 1),
                        tabs: <Widget>[
                          _AdminTab(
                            icon: Icons.dashboard_outlined,
                            label: 'Dashboard',
                          ),
                          _AdminTab(
                            icon: Icons.verified_user_outlined,
                            label: 'Verification',
                          ),
                          _AdminTab(
                            icon: Icons.people_outline_rounded,
                            label: 'Users',
                          ),
                          _AdminTab(
                            icon: Icons.receipt_long_outlined,
                            label: 'Bookings',
                          ),
                          _AdminTab(
                            icon: Icons.report_problem_outlined,
                            label: 'Complaints',
                          ),
                          _AdminTab(
                            icon: Icons.history_rounded,
                            label: 'Activity',
                          ),
                          _AdminTab(
                            icon: Icons.person_remove_outlined,
                            label: 'Deletions',
                          ),
                        ],
                      ),
'@

$newTabBar = @'
                      child: TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        physics: const BouncingScrollPhysics(),
                        dividerColor: Colors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicatorPadding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 3,
                        ),
                        indicator: BoxDecoration(
                          gradient: AppGradients.customerButton,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                          boxShadow: AppShadows.customerGlow,
                        ),
                        labelColor: Colors.white,
                        unselectedLabelColor: AppColors.customerTextSecondary,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                        tabs: const <Widget>[
                          _AdminTab(
                            icon: Icons.dashboard_outlined,
                            label: 'Dashboard',
                          ),
                          _AdminTab(
                            icon: Icons.verified_user_outlined,
                            label: 'Verification',
                          ),
                          _AdminTab(
                            icon: Icons.people_outline_rounded,
                            label: 'Users',
                          ),
                          _AdminTab(
                            icon: Icons.receipt_long_outlined,
                            label: 'Bookings',
                          ),
                          _AdminTab(
                            icon: Icons.report_problem_outlined,
                            label: 'Complaints',
                          ),
                          _AdminTab(
                            icon: Icons.history_rounded,
                            label: 'Activity',
                          ),
                          _AdminTab(
                            icon: Icons.person_remove_outlined,
                            label: 'Deletions',
                          ),
                        ],
                      ),
'@

$oldAdminTab = @'
class _AdminTab extends StatelessWidget {
  const _AdminTab({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tab(
      height: 44,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 13),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 7.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
'@

$newAdminTab = @'
class _AdminTab extends StatelessWidget {
  const _AdminTab({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tab(
      height: 48,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 15),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              fontSize: 10.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}
'@

$testContent = @'
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Admin Console uses readable scrollable Liquid Glass module navigation', () {
    final source = File(
      r'D:\servly\lib\features\admin\presentation\screens\admin_console_screen.dart',
    ).readAsStringSync();

    if (!source.contains('isScrollable: true,')) {
      fail('SERVLY_NAV_RED_SCROLLABLE_MISSING');
    }

    expect(source, contains('tabAlignment: TabAlignment.start,'));
    expect(source, contains('physics: const BouncingScrollPhysics(),'));
    expect(source, contains('indicator: BoxDecoration('));
    expect(source, contains('gradient: AppGradients.customerButton,'));
    expect(source, contains('labelColor: Colors.white,'));
    expect(source, contains('softWrap: false,'));
    expect(source, contains('letterSpacing: -0.1,'));
    expect(source, isNot(contains('isScrollable: false,')));

    const labels = <String>[
      "label: 'Dashboard'",
      "label: 'Verification'",
      "label: 'Users'",
      "label: 'Bookings'",
      "label: 'Complaints'",
      "label: 'Activity'",
      "label: 'Deletions'",
    ];

    var previousIndex = -1;
    for (final label in labels) {
      final index = source.indexOf(label);
      expect(index, greaterThan(previousIndex), reason: 'Tab order changed at $label');
      previousIndex = index;
    }

    expect(source, contains('length: 7,'));
    expect(source, contains('child: TabBarView('));
  });
}

'@

function Normalize-Lf([string]$Value) {
    return $Value.Replace("`r`n", "`n").Replace("`r", "`n")
}

function Count-Literal([string]$Text, [string]$Token) {
    if ([string]::IsNullOrEmpty($Token)) { return 0 }
    $count = 0
    $index = 0
    while ($true) {
        $found = $Text.IndexOf($Token, $index, [StringComparison]::Ordinal)
        if ($found -lt 0) { break }
        $count++
        $index = $found + $Token.Length
    }
    return $count
}

$currentN = Normalize-Lf $current
$oldTabBarN = (Normalize-Lf $oldTabBar).TrimEnd("`n")
$newTabBarN = (Normalize-Lf $newTabBar).TrimEnd("`n")
$oldAdminTabN = (Normalize-Lf $oldAdminTab).TrimEnd("`n")
$newAdminTabN = (Normalize-Lf $newAdminTab).TrimEnd("`n")

if ((Count-Literal $currentN $oldTabBarN) -ne 1) {
    throw "STOP: Expected exactly one audited Admin TabBar block. Nothing was changed."
}

if ((Count-Literal $currentN $oldAdminTabN) -ne 1) {
    throw "STOP: Expected exactly one audited _AdminTab widget. Nothing was changed."
}

$candidateN = $currentN.Replace($oldTabBarN, $newTabBarN)
$candidateN = $candidateN.Replace($oldAdminTabN, $newAdminTabN)

$protectedTokens = @(
    "DefaultTabController(",
    "length: 7,",
    "child: TabBarView(",
    "_DashboardTab(service: _adminService)",
    "_WorkerVerificationTab(",
    "_UsersTab(",
    "_BookingsTab(service: _adminService)",
    "_ComplaintsTab(",
    "_ActivityTab(service: _adminService)",
    "_DeletionTab(service: _adminService)",
    "tooltip: 'Admin Management'",
    "AppRoutes.adminManagement",
    "tooltip: 'Switch to Customer'",
    "_authController.updateMode(",
    "AppRoutes.customer",
    "user?.hasActiveAdminAuthority != true",
    "if (user?.isAdmin != true || user?.accountStatus != 'active')",
    "Future<bool> _setSuspended(",
    "VoidCallback onStarted,",
    "onStarted();",
    "const minimumBusyDuration = Duration(milliseconds: 400);",
    "final adminTabs = DefaultTabController.of(context);",
    "fetchAdminSummary(period: _period)"
)

foreach ($token in $protectedTokens) {
    $before = Count-Literal $currentN $token
    $after = Count-Literal $candidateN $token
    if ($before -lt 1) {
        throw "STOP: Expected protected source token is missing: $token"
    }
    if ($before -ne $after) {
        throw "STOP: Protected behavior would change: $token before=$before after=$after"
    }
}

$requiredNewTokens = @(
    "isScrollable: true,",
    "tabAlignment: TabAlignment.start,",
    "physics: const BouncingScrollPhysics(),",
    "indicator: BoxDecoration(",
    "gradient: AppGradients.customerButton,",
    "labelColor: Colors.white,",
    "softWrap: false,",
    "letterSpacing: -0.1,"
)

foreach ($token in $requiredNewTokens) {
    if (-not $candidateN.Contains($token)) {
        throw "STOP: Candidate navigation is missing: $token"
    }
}

if ($candidateN.Contains("isScrollable: false,")) {
    throw "STOP: Compressed fixed Admin TabBar still remains."
}

if ($candidateN.Contains($oldAdminTabN)) {
    throw "STOP: Old compressed _AdminTab widget still remains."
}

Write-Host "PASS: exact current Admin Console SHA verified." -ForegroundColor Green
Write-Host "PASS: compressed TabBar matched exactly once." -ForegroundColor Green
Write-Host "PASS: old _AdminTab widget matched exactly once." -ForegroundColor Green
Write-Host "PASS: all 7 modules and TabBarView architecture are protected." -ForegroundColor Green
Write-Host "PASS: Admin Management and Switch to Customer buttons are untouched." -ForegroundColor Green
Write-Host "PASS: suspension, busy-state, access, complaints and financial guards are untouched." -ForegroundColor Green
Write-Host ""
Write-Host "Candidate:" -ForegroundColor Cyan
Write-Host "  - Same position under Admin header"
Write-Host "  - Horizontal scroll instead of 7 squeezed columns"
Write-Host "  - Selected module uses teal gradient Liquid Glass pill"
Write-Host "  - Readable 10.2px labels and 15px icons"
Write-Host "  - Existing TabBarView swipe/navigation architecture preserved"
Write-Host "  - Navigation remains sticky because it stays outside the scrolling tab bodies"

if (-not $Apply) {
    Write-Host ""
    Write-Host "AUDIT PASSED - NOTHING WAS WRITTEN." -ForegroundColor Green
    Write-Host "Run again with -Apply to execute RED -> patch -> GREEN." -ForegroundColor Cyan
    exit 0
}

if (Test-Path -LiteralPath $TestPath) {
    throw "STOP: Regression test already exists at $TestPath. It was not overwritten."
}

$testDir = Split-Path -Parent $TestPath
New-Item -ItemType Directory -Path $testDir -Force | Out-Null
$utf8NoBom = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText($TestPath, (Normalize-Lf $testContent), $utf8NoBom)

Write-Host ""
Write-Host "TDD RED: running navigation contract before production edit..." -ForegroundColor Yellow
Push-Location $Root
try {
    $redLines = & flutter test $TestRelative 2>&1
    $redExit = $LASTEXITCODE
}
finally {
    Pop-Location
}
$redText = ($redLines | Out-String)

if ($redExit -eq 0) {
    Remove-Item -LiteralPath $TestPath -Force -ErrorAction SilentlyContinue
    throw "STOP: RED test unexpectedly passed before the redesign. Production source was not changed."
}

if (-not $redText.Contains("SERVLY_NAV_RED_SCROLLABLE_MISSING")) {
    Remove-Item -LiteralPath $TestPath -Force -ErrorAction SilentlyContinue
    Write-Host $redText
    throw "STOP: RED failed for an unexpected reason. Production source was not changed."
}

Write-Host "PASS: RED failed for the intended missing-scrollable-navigation reason." -ForegroundColor Green

$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$backupDir = Join-Path $BackupRoot "admin_scrollable_nav_final_icy_$stamp"
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
$backupFile = Join-Path $backupDir "admin_console_screen.dart"
Copy-Item -LiteralPath $Target -Destination $backupFile -Force

$lineBreak = if ($current.Contains("`r`n")) { "`r`n" } else { "`n" }
$candidate = $candidateN.Replace("`n", $lineBreak)
$bodyBytes = $utf8NoBom.GetBytes($candidate)

if ($hasBom) {
    [byte[]]$candidateBytes = New-Object byte[] ($bodyBytes.Length + 3)
    $candidateBytes[0] = 0xEF
    $candidateBytes[1] = 0xBB
    $candidateBytes[2] = 0xBF
    [Array]::Copy($bodyBytes, 0, $candidateBytes, 3, $bodyBytes.Length)
}
else {
    [byte[]]$candidateBytes = $bodyBytes
}

try {
    [IO.File]::WriteAllBytes($Target, $candidateBytes)

    Write-Host ""
    Write-Host "TDD GREEN: running navigation contract after production edit..." -ForegroundColor Yellow
    Push-Location $Root
    try {
        $greenLines = & flutter test $TestRelative 2>&1
        $greenExit = $LASTEXITCODE
    }
    finally {
        Pop-Location
    }

    if ($greenExit -ne 0) {
        $greenText = ($greenLines | Out-String)
        throw "GREEN test failed after patch.`n$greenText"
    }

    $written = [IO.File]::ReadAllText($Target)
    $writtenN = Normalize-Lf $written

    foreach ($token in $protectedTokens) {
        if ((Count-Literal $currentN $token) -ne (Count-Literal $writtenN $token)) {
            throw "Post-write protected behavior mismatch: $token"
        }
    }

    foreach ($token in $requiredNewTokens) {
        if (-not $writtenN.Contains($token)) {
            throw "Post-write navigation verification failed: $token"
        }
    }
}
catch {
    Copy-Item -LiteralPath $backupFile -Destination $Target -Force
    Remove-Item -LiteralPath $TestPath -Force -ErrorAction SilentlyContinue
    throw
}

$writtenHash = (Get-FileHash -LiteralPath $Target -Algorithm SHA256).Hash.ToUpperInvariant()

Write-Host ""
Write-Host "IMPLEMENTATION PASSED." -ForegroundColor Green
Write-Host "Backup: $backupDir" -ForegroundColor Yellow
Write-Host "Production SHA256: $writtenHash" -ForegroundColor Yellow
Write-Host "Regression test retained: $TestRelative" -ForegroundColor Green
Write-Host ""
Write-Host "No header button was removed or changed." -ForegroundColor Cyan
Write-Host "No Admin routing, backend, suspension, permissions, dashboard, complaint or financial behavior was changed." -ForegroundColor Cyan
Write-Host ""
Write-Host "Now verify formatting/analyzer:" -ForegroundColor Cyan
Write-Host "  dart format --output=none --set-exit-if-changed $Relative"
Write-Host "  flutter analyze $Relative $TestRelative"
Write-Host "  git diff --check"
Write-Host ""
