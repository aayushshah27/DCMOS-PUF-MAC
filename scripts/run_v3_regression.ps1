
$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "======================================"
Write-Host " DCMOS-PUF-MAC V3 RTL REGRESSION"
Write-Host "======================================"
Write-Host ""

$passed = 0
$failed = 0

function Invoke-Test {
    param(
        [string]$Name,
        [string[]]$CompileArgs,
        [string]$OutputFile
    )

    Write-Host ""
    Write-Host "TEST: $Name"
    Write-Host "--------------------------------------"

    & iverilog @CompileArgs

    if ($LASTEXITCODE -ne 0) {
        Write-Host "COMPILE FAILED: $Name" -ForegroundColor Red
        $script:failed++
        return
    }

    & vvp $OutputFile

    if ($LASTEXITCODE -eq 0) {
        Write-Host "RESULT: PASS" -ForegroundColor Green
        $script:passed++
    }
    else {
        Write-Host "RESULT: FAIL" -ForegroundColor Red
        $script:failed++
    }
}

# Single-instance test
Invoke-Test `
    -Name "V3 Single MAC" `
    -CompileArgs @(
        "-g2012",
        "-s", "mac_puf_top_v3_tb",
        "-o", "simulation\v3\reg_single.out",
        "rtl\v3\mac_puf_top_v3.v",
        "simulation\v3\mac_puf_top_v3_tb.v"
    ) `
    -OutputFile "simulation\v3\reg_single.out"

# Array tests
foreach ($N in @(8, 16, 32, 64, 80, 100)) {

    $Output = "simulation\v3\reg_array_$N.out"

    Invoke-Test `
        -Name "V3 $N MAC Array" `
        -CompileArgs @(
            "-g2012",
            "-DMAC_COUNT=$N",
            "-s", "mac_puf_array_v3_tb",
            "-o", $Output,
            "rtl\v3\mac_puf_top_v3.v",
            "rtl\v3\mac_puf_array_v3.v",
            "simulation\v3\mac_puf_array_v3_tb.v"
        ) `
        -OutputFile $Output
}

# Challenge test
Invoke-Test `
    -Name "V3 Challenge Verification" `
    -CompileArgs @(
        "-g2012",
        "-s", "mac_puf_top_v3_challenge_tb",
        "-o", "simulation\v3\reg_challenge.out",
        "rtl\v3\mac_puf_top_v3.v",
        "simulation\v3\mac_puf_top_v3_challenge_tb.v"
    ) `
    -OutputFile "simulation\v3\reg_challenge.out"

Write-Host ""
Write-Host "======================================"
Write-Host " V3 REGRESSION SUMMARY"
Write-Host "======================================"
Write-Host "Passed: $passed"
Write-Host "Failed: $failed"
Write-Host "Total : $($passed + $failed)"
Write-Host ""

if ($failed -eq 0) {
    Write-Host "ALL V3 REGRESSION TESTS PASSED" -ForegroundColor Green
    exit 0
}
else {
    Write-Host "V3 REGRESSION FAILED" -ForegroundColor Red
    exit 1
}
