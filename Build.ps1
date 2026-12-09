#Requires -Version 5.0

Begin {
  $ErrorActionPreference = "stop"
}

Process {
  function Exec([scriptblock]$Command) {
    & $Command
    if ($LASTEXITCODE -ne 0) {
      throw ("An error occurred while executing command: {0}" -f $Command)
    }
  }

  $workingDir = $PSScriptRoot
  $outputDir = Join-Path $PSScriptRoot ".output"
  $nupkgsPath = Join-Path $outputDir "*.nupkg"

  try {
    Push-Location $workingDir
    Remove-Item $outputDir -Force -Recurse -ErrorAction SilentlyContinue

    # Install GitVersion which is specified in the .config/dotnet-tools.json
    # https://learn.microsoft.com/en-us/dotnet/core/tools/local-tools-how-to-use
    Exec { & dotnet tool restore }

    # Let GitVersion compute the NuGet package version
    $version = Exec { & dotnet dotnet-gitversion /output json /showvariable SemVer }

    # Generate .editorconfig files for analyzers
    Exec { & dotnet run --project=tools/ConfigurationFilesGenerator/ConfigurationFilesGenerator.csproj --configuration Release }

    # Pack using NuGet.exe
    Exec { & dotnet pack Workleap.DotNet.CodingStandards.csproj --output $outputDir -p:NuspecProperties=version=$version }

    # Run tests
    Exec { & dotnet test --solution wl-dotnet-codingstandards.slnx --configuration Release --output Detailed }

    # Push to a NuGet feed if the environment variables are set
    if (-not [string]::IsNullOrEmpty($env:NUGET_SOURCE) -and -not [string]::IsNullOrEmpty($env:NUGET_API_KEY)) {
      Exec { & dotnet nuget push "$nupkgsPath" -s $env:NUGET_SOURCE -k $env:NUGET_API_KEY --skip-duplicate }
    }
  }
  finally {
    Pop-Location
  }
}
