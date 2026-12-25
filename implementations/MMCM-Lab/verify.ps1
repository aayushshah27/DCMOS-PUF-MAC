# Offline evidence check. Run from the standalone MMCM lab root.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$rows = @(Import-Csv evidence/phase.csv)
if ($rows.Count -ne 36) {throw 'Expected 36 samples'}
$points = @(0,-1,-28,-56,-28,0,28,56,0)
$previous=0
$ack=0
$bad=0
for ($i=0; $i -lt $points.Count; $i++){
    $step=$points[$i]
    $ack+=[Math]::Abs($step-$previous)
    $previous=$step
    for($j=0;$j -lt 4;$j++){
        $n=4*$i+$j
        $r=$rows[$n]
        $offset=[int]$r.shadow_ps - [int]$r.main_ps
        $delta=[Math]::Abs($offset-(10000+$step*1000.0/56))
        if ([int]$r.sample -ne ($n+1) -or [int]$r.acknowledged -ne $ack -or [int]$r.steps -ne $step -or $r.locked -ne '1') {throw "Handshake $n"}
        if ($delta -gt 5 -or $offset -ne [int]$r.measured_ps -or [int]$r.main_ps%20000 -ne [int]$rows[0].main_ps%20000) {throw "Timing $n"}
        if ($j -and ([int]$r.main_ps-[int]$rows[$n-1].main_ps) -ne 20000) {throw "Period $n"}
        $xor=[int]$r.launched -bxor [int]$r.sampled
        if ($xor -ne [int]$r.disagree -or $xor -ne [int]($offset -lt 9600)) {throw "Dummy capture $n"}
        $bad+=$xor
    }
}
if ($bad -ne 12 -or $ack -ne 224) {throw 'Summary mismatch'}
if (!(Select-String -Path evidence/xsim.txt -SimpleMatch 'PHASE_LAB_PASS requests=224 acknowledgements=224')) {throw 'Missing XSim PASS'}
Write-Output "PASS $ack phase commands, 36 settled samples, $bad simulated early captures"
