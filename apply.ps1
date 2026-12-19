# Apply the patched files to a local uv tool install of winui-mcp-server 0.3.0
$ErrorActionPreference = 'Stop'

$target = Join-Path $env:APPDATA 'uv\tools\winui-mcp-server\Lib\site-packages\winui_mcp'
if (-not (Test-Path $target)) {
    throw "winui-mcp-server is not installed via uv tool at '$target'. Install first: uv tool install --force --with 'mcp<2' winui-mcp-server"
}

$src = Join-Path $PSScriptRoot 'winui_mcp'
Copy-Item -Path (Join-Path $src 'driver.py') -Destination (Join-Path $target 'driver.py') -Force
Copy-Item -Path (Join-Path $src 'skills_library.py') -Destination (Join-Path $target 'skills_library.py') -Force

Write-Output "Patched: $target"
Write-Output "Reconnect the 'winui' MCP server (or restart the IDE) to load the new code."
