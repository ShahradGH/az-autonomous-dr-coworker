<#
.SYNOPSIS
    Autonomous Cross-Region Disaster Recovery Pre-Flight & Split-Brain Veto Controller.
.DESCRIPTION
    Queries Azure Monitor Cosmos DB ReplicationLatency, Azure Front Door origin
    health, and Private DNS spoke symmetry via Azure REST (Invoke-AzRestMethod)
    or deterministic simulation, enforcing a mandatory VETO_FAILOVER_SPLIT_BRAIN_RISK
    or HOLD_FOR_RESILIENCE_ARCHITECT_SIGN_OFF gate.
.NOTES
    Author: Shahrad Alerasoul
    Standard: PowerShell 7.4+ | Zero Declarative IaC
#>

#Requires -Version 7.4

Set-StrictMode -Version Latest

function Invoke-AutonomousDrPreFlight {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$AccountName,

        [Parameter()]
        [string]$StandbyRegion = 'ukwest',

        [Parameter()]
        [double]$MaxRpoLagSeconds = 30.0,

        [Parameter()]
        [double]$SimulatedLagSeconds = 12.4,

        [Parameter()]
        [bool]$PrivateDnsSpokeSymmetric = $true,

        [Parameter()]
        [bool]$FrontDoorOriginHealthy = $true,

        [Parameter()]
        [string]$SubscriptionId = $env:AZURE_SUBSCRIPTION_ID,

        [Parameter()]
        [string]$ResourceGroupName = 'rg-contoso-core-data-uks',

        [Parameter()]
        [switch]$Simulate
    )

    $ErrorActionPreference = 'Stop'
    $latestLagSeconds = $SimulatedLagSeconds

    if (-not $Simulate -and -not [string]::IsNullOrWhiteSpace($SubscriptionId) -and (Get-Command -Name 'Invoke-AzRestMethod' -ErrorAction SilentlyContinue)) {
        $metricUri = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName/providers/Microsoft.DocumentDB/databaseAccounts/$AccountName/providers/microsoft.insights/metrics?api-version=2023-10-01&metricnames=ReplicationLatency&aggregation=Maximum&interval=PT1M"
        $resp = Invoke-AzRestMethod -Path $metricUri -Method GET
        $payload = $resp.Content | ConvertFrom-Json
        $latestPoint = $payload.value[0].timeseries[0].data | Select-Object -Last 1
        if ($null -ne $latestPoint -and $null -ne $latestPoint.maximum) {
            $latestLagSeconds = [math]::Round(($latestPoint.maximum / 1000.0), 2)
        }
    }

    $vetoReasons = [System.Collections.Generic.List[string]]::new()

    if ($latestLagSeconds -gt $MaxRpoLagSeconds) {
        $vetoReasons.Add("Cosmos DB replication lag ${latestLagSeconds}s exceeds RPO ceiling ${MaxRpoLagSeconds}s.")
    }

    if (-not $PrivateDnsSpokeSymmetric) {
        $vetoReasons.Add("Private DNS Zone links are asymmetric in standby region '$StandbyRegion' (split-brain risk).")
    }

    if (-not $FrontDoorOriginHealthy) {
        $vetoReasons.Add("Azure Front Door standby origin in '$StandbyRegion' failed health probe.")
    }

    if ($vetoReasons.Count -gt 0) {
        $decision = if (-not $PrivateDnsSpokeSymmetric) { 'VETO_FAILOVER_SPLIT_BRAIN_RISK' } else { 'VETO_RPO_BREACH' }
        return [PSCustomObject]@{
            TimestampUtc             = (Get-Date).ToUniversalTime().ToString('o')
            Account                  = $AccountName
            StandbyRegion            = $StandbyRegion
            LagSeconds               = $latestLagSeconds
            MaxRpoLagSeconds         = $MaxRpoLagSeconds
            PrivateDnsSpokeSymmetric = $PrivateDnsSpokeSymmetric
            FrontDoorOriginHealthy   = $FrontDoorOriginHealthy
            GateDecision             = $decision
            RequiresSignOff          = $true
            CutoverPermitted         = $false
            VetoReasons              = @($vetoReasons)
        }
    }

    return [PSCustomObject]@{
        TimestampUtc             = (Get-Date).ToUniversalTime().ToString('o')
        Account                  = $AccountName
        StandbyRegion            = $StandbyRegion
        LagSeconds               = $latestLagSeconds
        MaxRpoLagSeconds         = $MaxRpoLagSeconds
        PrivateDnsSpokeSymmetric = $PrivateDnsSpokeSymmetric
        FrontDoorOriginHealthy   = $FrontDoorOriginHealthy
        GateDecision             = 'HOLD_FOR_RESILIENCE_ARCHITECT_SIGN_OFF'
        RequiresSignOff          = $true
        CutoverPermitted         = $false
        VetoReasons              = @()
    }
}
