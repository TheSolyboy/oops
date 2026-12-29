# No credentials, provider calls, or external programs needed.
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot) 'oops.ps1')

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw $Message }
}

$records = @(
  [pscustomobject]@{ InvocationInfo = [pscustomobject]@{HistoryId = 10}; Message = 'unrelated error' }
  [pscustomobject]@{ InvocationInfo = [pscustomobject]@{HistoryId = 11}; Message = 'matching error' }
)
$matched = Get-OopsPreviousError -HistoryId 11 -ErrorRecords $records
Assert-True ($matched -match 'matching error') 'Matching history error should be kept'
Assert-True ($matched -notmatch 'unrelated error') 'Unrelated history error should not be used'
Assert-True ((Get-OopsPreviousError -HistoryId 12 -ErrorRecords $records) -eq '') 'Missing error should return empty text'
Assert-True ((Get-OopsPreviousError -HistoryId -1 -ErrorRecords $records) -eq '') 'Unknown history ID should not match'
$longRecord = [pscustomobject]@{ InvocationInfo = [pscustomobject]@{HistoryId = 13}; Message = ('x' * 5000) }
Assert-True ((Get-OopsPreviousError -HistoryId 13 -ErrorRecords @($longRecord)).Length -le 4000) 'Error text should be bounded'

# Simulate a previous command that may already have changed state. The
# correction flow must never execute it to obtain diagnostics.
$script:replays = 0
$script:capturedCommand = ''
$script:capturedError = ''
function Get-History {
  param($ErrorAction)
  @(
    [pscustomobject]@{ Id = 999999; CommandLine = '$script:replays++; throw "failure"' }
    [pscustomobject]@{ Id = 1000000; CommandLine = 'oops' }
  )
}
function Get-OopsConfig { [pscustomobject]@{ Provider = 'mock'; Model = 'mock' } }
function Invoke-OopsRequest {
  param($Config, $Command, $ErrorText)
  $script:capturedCommand = $Command
  $script:capturedError = $ErrorText
  return 'Write-Output "fixed"'
}
function Read-Host { param($Prompt) return 'n' }

oops
Assert-True ($script:replays -eq 0) 'The previous command was replayed'
Assert-True ($script:capturedCommand -eq '$script:replays++; throw "failure"') 'The previous non-oops command should be sent'
Assert-True ($script:capturedError -eq 'No matching error was retained by PowerShell.') 'Missing diagnostics should use an explicit fallback'
Write-Host 'PowerShell regression tests passed'
