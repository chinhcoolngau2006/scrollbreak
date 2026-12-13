# Builds scrollbreak.exe with the compiler included in Windows.
$ErrorActionPreference = 'Stop'
$exe = "$PSScriptRoot\scrollbreak.exe"
Add-Type -Path "$PSScriptRoot\app\ScrollbreakApp.cs" -ReferencedAssemblies System.Windows.Forms, System.Drawing `
    -OutputAssembly $exe -OutputType WindowsApplication
Write-Host "Built $exe"
