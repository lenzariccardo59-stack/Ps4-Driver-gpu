# Set the ps4gpu thermal/power profile (Ps4GpuPowerMode) on the PS4's Windows.
# Run as Administrator (set-power.cmd N does that). Logs to set-power.log next to this script.
#
#   0  prudent (default):    pacing starts at 80 C, stops at 75 C, floor at 90 C (about 30 fps, 20 fps at 90 C)
#   1  performance:         pacing starts at 85 C, stops at 80 C, floor at 95 C (about 60 fps, 20 fps at 95 C)
#   2  silent:              pacing starts at 72 C, stops at 68 C, floor at 85 C (about 30 fps, 15 fps at 85 C)
#
# The driver never writes a GPU clock or voltage: the profile only paces presents while the APU is hot.
# The value is read when the GPU starts, so reboot (or restart the device) after running this.
param([Parameter(Mandatory)][ValidateRange(0, 2)][int]$Mode)
$Dir = $PSScriptRoot
if (-not $Dir) { $Dir = (Get-Location).Path }
Start-Transcript -Path (Join-Path $Dir 'set-power.log') -Force | Out-Null
try {
    $gpu = @(Get-PnpDevice -PresentOnly | Where-Object InstanceId -like 'PCI\VEN_1002&DEV_9922*')[0]
    if (-not $gpu) { throw 'no PCI\VEN_1002&DEV_9922 device is present' }
    $service = (Get-PnpDeviceProperty -InstanceId $gpu.InstanceId -KeyName DEVPKEY_Device_Service).Data
    if ($service -ne 'ps4gpu') { throw "the GPU is driven by '$service', not by ps4gpu: run install.cmd first" }
    $driver = (Get-PnpDeviceProperty -InstanceId $gpu.InstanceId -KeyName DEVPKEY_Device_Driver).Data
    $key = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$driver"
    if (-not (Test-Path $key)) { throw "driver key not found: $key" }
    $before = (Get-ItemProperty $key -Name Ps4GpuPowerMode -ErrorAction SilentlyContinue).Ps4GpuPowerMode
    Set-ItemProperty $key -Name Ps4GpuPowerMode -Type DWord -Value $Mode
    $name = @('prudent', 'performance', 'silent')[$Mode]
    Write-Host "Ps4GpuPowerMode: $before -> $Mode ($name)   ($key)"
    Write-Host 'It takes effect at the next start of the device: reboot, or'
    Write-Host "    pnputil /restart-device `"$($gpu.InstanceId)`""
    Write-Host 'No GPU clock or voltage is written by the driver; only present pacing while hot.'
} catch {
    Write-Host "FAILED: $_"
} finally {
    Stop-Transcript | Out-Null
}
