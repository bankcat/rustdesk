# Patch .github\workflows\kvm-android.yml:
#  1) add a fast Dart check job (kvm-analyze) and make the Android build wait for it
#     -> broken Dart code fails in a few minutes instead of after the 12-minute Rust build
#  2) cancel an older running build when a new commit is pushed
# Run from the rustdesk folder:
#   powershell -ExecutionPolicy Bypass -File .\patch-kvm-workflow.ps1

$ErrorActionPreference = 'Stop'
$f = '.github\workflows\kvm-android.yml'
if (-not (Test-Path $f)) { throw "Not found: $f - run this from the rustdesk folder" }
$t = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $f))
if ($t.Contains('kvm-analyze:')) { Write-Host 'Already patched - nothing to do.'; exit 0 }
$nl = "`n"
if ($t.Contains("`r`n")) { $t = $t.Replace("`r`n", "`n") }

# 1) concurrency block before "jobs:"
$conc = @'
concurrency:
  group: kvm-${{ github.ref }}
  cancel-in-progress: true

'@
$i = $t.IndexOf("`njobs:")
if ($i -lt 0) { throw 'Could not find the jobs: line' }
$t = $t.Insert($i + 1, $conc)

# 2) Android build waits for the analyze job
$old = "    needs: [generate-bridge]`n"
$new = "    needs: [generate-bridge, kvm-analyze]`n"
if (-not $t.Contains($old)) { throw 'Could not find "needs: [generate-bridge]" in the Android job' }
$t = $t.Replace($old, $new)

# 3) the analyze job (appended at the end)
$job = @'

  kvm-analyze:
    name: kvm analyze (fast dart check)
    runs-on: ubuntu-24.04
    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Set up Flutter
        uses: subosito/flutter-action@v2
        with:
          flutter-version: ${{ env.ANDROID_FLUTTER_VERSION }}
          cache: true

      - name: Analyze KVM files
        working-directory: flutter
        run: |
          flutter pub get
          flutter analyze --no-pub 2>&1 | tee analyze.txt || true
          echo "---- KVM findings ----"
          grep -E 'lib/mobile/kvm/' analyze.txt || echo "(none)"
          if grep -E '^\s*error\b.*lib/mobile/kvm/' analyze.txt; then
            echo "::error::Dart errors found in lib/mobile/kvm (see log above)"
            exit 1
          fi
'@
$t = $t.TrimEnd() + "`n" + $job + "`n"

[System.IO.File]::WriteAllText((Join-Path (Get-Location) $f), $t, (New-Object System.Text.UTF8Encoding $false))
Write-Host "Patched $f"
Write-Host "Check: " ($t -split "`n" | Select-String -Pattern 'kvm-analyze|cancel-in-progress|^  [a-zA-Z0-9_-]+:\s*$' | ForEach-Object { $_.Line.Trim() }) 
