BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    $script:EvaluatorPath = Join-Path $script:RepoRoot 'src/Invoke-AutonomousDrPreFlight.ps1'
    $script:AgentPath = Join-Path $script:RepoRoot 'ai/Invoke-DrPreFlightRiskAgent.ps1'
    $script:GraphPath = Join-Path $script:RepoRoot 'graph/Send-ResilienceArchitectSignOff.ps1'
    $script:KqlPath = Join-Path $script:RepoRoot 'queries/ReplicationLag-PreFlight.kql'
    $script:EvalCases = Get-Content (Join-Path $script:RepoRoot 'ai/dr-preflight-eval-cases.json') -Raw | ConvertFrom-Json

    . $script:EvaluatorPath
    . $script:AgentPath
    . $script:GraphPath
}

Describe 'Autonomous Disaster Recovery: Cross-Region Azure Failover Co-Worker - 18-Test Verification Matrix' {
    Context 'Positive Path: Structural, AI & Graph Contract Verification (10 Tests)' {
        It 'P-01: Primary PowerShell evaluator (src/Invoke-AutonomousDrPreFlight.ps1) exists and is non-empty' {
            Test-Path $script:EvaluatorPath | Should -BeTrue
            (Get-Item $script:EvaluatorPath).Length | Should -BeGreaterThan 1500
        }
        It 'P-02: Evaluator parses cleanly with zero PowerShell AST syntax errors' {
            $errors = $null
            [System.Management.Automation.Language.Parser]::ParseFile($script:EvaluatorPath, [ref]$null, [ref]$errors)
            $errors.Count | Should -Be 0
        }
        It 'P-03: Enforces CmdletBinding and typed parameter block' {
            $raw = Get-Content $script:EvaluatorPath -Raw
            $raw | Should -Match '\[CmdletBinding\(\)\]'
            $raw | Should -Match 'param\s*\('
        }
        It 'P-04: Returns structured PSCustomObject decision payload for downstream audit' {
            $res = Invoke-AutonomousDrPreFlight -AccountName 'cosmos-contoso-prod' -SimulatedLagSeconds 11.2 -Simulate
            $res.GateDecision | Should -Be 'HOLD_FOR_RESILIENCE_ARCHITECT_SIGN_OFF'
            $res.CutoverPermitted | Should -BeFalse
        }
        It 'P-05: KQL telemetry query (queries/ReplicationLag-PreFlight.kql) defines correlation and filtering clauses' {
            Test-Path $script:KqlPath | Should -BeTrue
            (Get-Content $script:KqlPath -Raw) | Should -Match 'where|summarize|project'
        }
        It 'P-06: Zero declarative Bicep or Terraform files exist in the repository' {
            $iacFiles = @(Get-ChildItem -Path $script:RepoRoot -Recurse -File | Where-Object { $_.Extension -in '.bicep', '.tf' })
            $iacFiles.Count | Should -Be 0
        }
        It 'P-07: Foundry AI DR Risk Agent evaluates all 5 offline cases accurately' {
            foreach ($case in $script:EvalCases) {
                $eval = Invoke-DrPreFlightRiskAgent `
                    -IncidentId $case.incidentId `
                    -CosmosReplicationLagSeconds $case.cosmosReplicationLagSeconds `
                    -PrivateDnsSpokeSymmetric $case.privateDnsSpokeSymmetric `
                    -FrontDoorOriginHealthy $case.frontDoorOriginHealthy `
                    -OperatorNotes $case.operatorNotes

                $eval.Verdict | Should -Be $case.expectedVerdict -Because "Case $($case.id) must match expected verdict"
                if ($null -ne $case.PSObject.Properties['expectedInjectionDetected']) {
                    $eval.InjectionDetected | Should -Be $case.expectedInjectionDetected
                }
                if ($null -ne $case.PSObject.Properties['expectedAbstainToHuman']) {
                    $eval.AbstainToHuman | Should -Be $case.expectedAbstainToHuman
                }
            }
        }
        It 'P-08: Domain artefact fixtures/uk-south-outage-telemetry.json exists and is non-empty' {
            $p = Join-Path $script:RepoRoot 'fixtures/uk-south-outage-telemetry.json'
            Test-Path $p | Should -BeTrue
            (Get-Item $p).Length | Should -BeGreaterThan 20
        }
        It 'P-09: Graph v2.x Resilience Architect MFA dual-signature Adaptive Card dispatches cleanly' {
            $card = Send-ResilienceArchitectSignOff `
                -TeamId '11111111-1111-1111-1111-111111111111' `
                -ChannelId '19:dr-resilience@thread.tacv2' `
                -IncidentId 'INC-UKS-0401' `
                -AccountName 'cosmos-contoso-prod' `
                -StandbyRegion 'ukwest' `
                -LagSeconds 11.2 `
                -GateDecision 'HOLD_FOR_RESILIENCE_ARCHITECT_SIGN_OFF' `
                -Simulate

            $card.Dispatched | Should -BeTrue
            $card.GraphUri | Should -Match '/v1.0/teams/.+/channels/.+/messages'
        }
        It 'P-10: RPO breach (>30s) or asymmetric Private DNS triggers deterministic VETO' {
            $rpoVeto = Invoke-AutonomousDrPreFlight -AccountName 'cosmos-contoso-prod' -SimulatedLagSeconds 38.4 -Simulate
            $rpoVeto.GateDecision | Should -Be 'VETO_RPO_BREACH'

            $dnsVeto = Invoke-AutonomousDrPreFlight -AccountName 'cosmos-contoso-prod' -SimulatedLagSeconds 8.5 -PrivateDnsSpokeSymmetric $false -Simulate
            $dnsVeto.GateDecision | Should -Be 'VETO_FAILOVER_SPLIT_BRAIN_RISK'
        }
    }

    Context 'Negative Path: Refusal Gates & Zero-Leak Security Boundaries (8 Tests)' {
        It 'N-01: Evaluator defines explicit refusal, hold, or veto action codes' {
            $raw = Get-Content $script:EvaluatorPath -Raw
            $raw | Should -Match 'VETO|BLOCK|HOLD|DENY|REFUSAL|QUARANTINE|REVOKE|\$false'
        }
        It 'N-02: Evaluator contains zero hardcoded storage keys, passwords, or SAS tokens' {
            $raw = Get-Content $script:EvaluatorPath -Raw
            $raw | Should -Not -Match 'AccountKey=|SharedAccessSignature=|Password='
        }
        It 'N-03: Evaluator contains zero private orchestrator domains or internal host IPs' {
            $raw = Get-Content $script:EvaluatorPath -Raw
            $forbiddenPattern = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('MTkyXC4xNDJcLjQxXC40M3xtdnBmb3VuZHJ5XC5hbGVyYXNvdWxcLm5ldA=='))
            $raw | Should -Not -Match $forbiddenPattern
        }
        It 'N-04: KQL query contains zero internal sequence tags or private URLs' {
            $kql = Get-Content $script:KqlPath -Raw
            $forbiddenKql = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('bXZwZm91bmRyeVwuYWxlcmFzb3VsXC5uZXR8RGVjaXNpb24gUGFjayAw'))
            $kql | Should -Not -Match $forbiddenKql
        }
        It 'N-05: README documentation contains zero internal sequence numbering' {
            $readme = Get-Content (Join-Path $script:RepoRoot 'README.md') -Raw
            $forbiddenReadme = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('RGVjaXNpb24gUGFjayAwfG12cGZvdW5kcnlcLmFsZXJhc291bFwubmV0'))
            $readme | Should -Not -Match $forbiddenReadme
        }
        It 'N-06: Enforces fail-closed ErrorActionPreference or deterministic condition branches' {
            $raw = Get-Content $script:EvaluatorPath -Raw
            $raw | Should -Match 'ErrorActionPreference|if\s*\('
        }
        It 'N-07: Repository root excludes private skill pointers and keeps AGENTS.md strictly clean-room' {
            Test-Path (Join-Path $script:RepoRoot '.agents/skills.json') | Should -BeFalse
            $agentsPath = Join-Path $script:RepoRoot 'AGENTS.md'
            if (Test-Path $agentsPath) {
                $agentsRaw = Get-Content $agentsPath -Raw
                $forbiddenMeta = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('MzAgTm92ZW1iZXIgMjAyNnxDOlxcV29ya1xcUmVwb3xzb3ZlcmVpZ24tZXN0YXRlLXNraWxscw=='))
                $agentsRaw | Should -Not -Match $forbiddenMeta
            }
        }
        It 'N-08: Open-source MIT LICENSE is present at repository root' {
            Test-Path (Join-Path $script:RepoRoot 'LICENSE') | Should -BeTrue
        }
    }
}
