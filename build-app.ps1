# Builds scrollbreak.exe with the compiler included in Windows.
$ErrorActionPreference = 'Stop'
$options = New-Object CodeDom.Compiler.CompilerParameters
$options.GenerateExecutable = $true
$options.OutputAssembly = "$PSScriptRoot\scrollbreak.exe"
$options.CompilerOptions = "/target:winexe /win32icon:`"$PSScriptRoot\app\scrollbreak.ico`""
[void]$options.ReferencedAssemblies.AddRange(@('System.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll'))
[void]$options.EmbeddedResources.Add("$PSScriptRoot\app\scrollbreak.ico")
$result = (New-Object Microsoft.CSharp.CSharpCodeProvider).CompileAssemblyFromFile($options, "$PSScriptRoot\app\ScrollbreakApp.cs")
if ($result.Errors.HasErrors) { throw ($result.Errors | Out-String) }
Write-Host "Built $($options.OutputAssembly)"
