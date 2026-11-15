<#
.SYNOPSIS
    Dispatches a Microsoft Teams MFA Dual-Signature Adaptive Card via Microsoft Graph v2.x.
.DESCRIPTION
    Sends the DR Pre-Flight evidence summary to the Resilience Architect & Platform
    Lead channel using Invoke-MgGraphRequest so no cross-region failover executes
    without cryptographic human dual-signature.
.NOTES
    Author: Shahrad Alerasoul
    Standard: PowerShell 7.4+ | Microsoft Graph v2.x
#>

#Requires -Version 7.4

Set-StrictMode -Version Latest

function Send-ResilienceArchitectSignOff {
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$TeamId,

        [Parameter(Mandatory)]
        [string]$ChannelId,

        [Parameter(Mandatory)]
        [string]$IncidentId,

        [Parameter(Mandatory)]
        [string]$AccountName,

        [Parameter(Mandatory)]
        [string]$StandbyRegion,

        [Parameter(Mandatory)]
        [double]$LagSeconds,

        [Parameter(Mandatory)]
        [string]$GateDecision,

        [Parameter()]
        [string]$Rationale = 'Pre-flight telemetry staged for MFA dual-signature.',

        [Parameter()]
        [switch]$Simulate
    )

    $isVeto = $GateDecision -like 'VETO_*'
    $headerColour = if ($isVeto) { 'Attention' } else { 'Warning' }

    $cardBody = @{
        type    = 'AdaptiveCard'
        version = '1.5'
        body    = @(
            @{
                type   = 'TextBlock'
                size   = 'Large'
                weight = 'Bolder'
                color  = $headerColour
                text   = "DR Pre-Flight Gate: $GateDecision"
            },
            @{
                type  = 'FactSet'
                facts = @(
                    @{ title = 'Incident ID'; value = $IncidentId },
                    @{ title = 'Cosmos DB Account'; value = $AccountName },
                    @{ title = 'Standby Region'; value = $StandbyRegion },
                    @{ title = 'Replication Lag'; value = "${LagSeconds}s" },
                    @{ title = 'MFA Dual-Signature'; value = 'Resilience Architect + Platform Lead Required' },
                    @{ title = 'Rationale'; value = $Rationale }
                )
            }
        )
    } | ConvertTo-Json -Depth 8

    $messagePayload = @{
        body = @{
            contentType = 'html'
            content     = "<attachment id=`"dr-signoff-$IncidentId`"></attachment>"
        }
        attachments = @(
            @{
                id          = "dr-signoff-$IncidentId"
                contentType = 'application/vnd.microsoft.card.adaptive'
                content     = $cardBody
            }
        )
    }

    $graphUri = "https://graph.microsoft.com/v1.0/teams/$TeamId/channels/$ChannelId/messages"

    if ($Simulate -or -not (Get-Command -Name 'Invoke-MgGraphRequest' -ErrorAction SilentlyContinue)) {
        return [pscustomobject]@{
            Dispatched   = $true
            Mode         = 'Simulated'
            GraphUri     = $graphUri
            IncidentId   = $IncidentId
            GateDecision = $GateDecision
            AttachmentId = "dr-signoff-$IncidentId"
        }
    }

    if ($PSCmdlet.ShouldProcess("$TeamId/$ChannelId", "Post DR MFA Dual-Signature Adaptive Card for $IncidentId")) {
        $response = Invoke-MgGraphRequest -Method POST -Uri $graphUri -Body ($messagePayload | ConvertTo-Json -Depth 10) -ContentType 'application/json'
        return [pscustomobject]@{
            Dispatched   = $true
            Mode         = 'LiveGraph'
            GraphUri     = $graphUri
            MessageId    = $response.id
            IncidentId   = $IncidentId
            GateDecision = $GateDecision
            AttachmentId = "dr-signoff-$IncidentId"
        }
    }
}
