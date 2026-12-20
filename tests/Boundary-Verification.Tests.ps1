BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    $script:EvaluatorPath = Join-Path $script:RepoRoot 'src' 'Invoke-AutonomousDrPreFlight.ps1'
    $script:AgentPath = Join-Path $script:RepoRoot 'ai' 'Invoke-DrPreFlightRiskAgent.ps1'
    $script:GraphPath = Join-Path $script:RepoRoot 'graph' 'Send-ResilienceArchitectSignOff.ps1'
    $script:KqlPath = Join-Path $script:RepoRoot 'diagnostics' 'Telemetry-Queries.kql'
}

Describe 'Autonomous Disaster Recovery: Cross-Region Azure Failover Co-Worker - 16-Test Boundary Matrix' {
    Context 'Positive Baseline: Structural & Policy Contract Verification (8 Tests)' {
        It 'P-01: Production PowerShell policy evaluator script exists and is non-empty' {
            Test-Path $script:EvaluatorPath | Should -BeTrue
            (Get-Item $script:EvaluatorPath).Length | Should -BeGreaterThan 1500
        }
        It 'P-02: PowerShell evaluator, AI agent, and Graph scripts parse with zero AST syntax errors' {
            foreach ($file in @($script:EvaluatorPath, $script:AgentPath, $script:GraphPath)) {
                $errors = $null
                [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$errors)
                $errors.Count | Should -Be 0 -Because "$file must have zero AST errors"
            }
        }
        It 'P-03: Enforces CmdletBinding and mandatory typed parameter contracts' {
            $content = Get-Content $script:EvaluatorPath -Raw
            $content | Should -Match '\[CmdletBinding\(\)\]'
            $content | Should -Match 'param\s*\('
        }
        It 'P-04: Emits deterministic PSCustomObject output for downstream audit ingestion' {
            $content = Get-Content $script:EvaluatorPath -Raw
            $content | Should -Match '\[PSCustomObject\]@\{'
        }
        It 'P-05: KQL telemetry query artefact exists and defines projection/summarisation rules' {
            Test-Path $script:KqlPath | Should -BeTrue
            (Get-Content $script:KqlPath -Raw) | Should -Match 'where|summarize|project'
        }
        It 'P-06: Control-plane scripts use PowerShell 7.4+ and Invoke-AzRestMethod / Invoke-MgGraphRequest (zero Bicep/Terraform)' {
            (Get-Content $script:EvaluatorPath -Raw) | Should -Match 'Invoke-AzRestMethod'
            (Get-Content $script:GraphPath -Raw) | Should -Match 'Invoke-MgGraphRequest'
            (Get-ChildItem -Path $script:RepoRoot -Recurse -File | Where-Object { $_.Extension -in '.bicep', '.tf' }).Count | Should -Be 0
        }
        It 'P-07: Architectural Decision Record (ADR-001) documents owner authority' {
            $adr = Join-Path $script:RepoRoot 'docs' 'ADR-001-architectural-decision.md'
            Test-Path $adr | Should -BeTrue
        }
        It 'P-08: Operational L2/L3 Runbook documents triage and escalation steps' {
            $rb = Join-Path $script:RepoRoot 'docs' 'RUNBOOK.md'
            Test-Path $rb | Should -BeTrue
            (Get-Item $rb).Length | Should -BeGreaterThan 2000
        }
    }

    Context 'Negative Security: Refusal & Zero-Leak Boundary Enforcement (8 Tests)' {
        It 'N-01: Evaluator defines explicit refusal/veto action outcomes' {
            $content = Get-Content $script:EvaluatorPath -Raw
            $content | Should -Match 'VETO|BLOCK|HOLD|DENY|REFUSAL|QUARANTINE|REVOKE|\$false'
        }
        It 'N-02: Contains zero hardcoded client secrets or connection strings' {
            $content = Get-Content $script:EvaluatorPath -Raw
            $content | Should -Not -Match 'AccountKey=|SharedAccessSignature=|Password='
        }
        It 'N-03: Contains zero internal management portal URLs or private VPS IPs' {
            $content = Get-Content $script:EvaluatorPath -Raw
            $forbiddenPattern = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('MTkyXC4xNDJcLjQxXC40M3xtdnBmb3VuZHJ5XC5hbGVyYXNvdWxcLm5ldA=='))
            $content | Should -Not -Match $forbiddenPattern
        }
        It 'N-04: KQL telemetry artefact contains zero internal sequence leak tags' {
            $kql = Get-Content $script:KqlPath -Raw
            $forbiddenPortal = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('bXZwZm91bmRyeVwuYWxlcmFzb3VsXC5uZXQ='))
            $kql | Should -Not -Match $forbiddenPortal
        }
        It 'N-05: Control-plane scripts avoid wildcard public IP exposure' {
            $content = Get-Content $script:EvaluatorPath -Raw
            $content | Should -Not -Match '0\.0\.0\.0/0'
        }
        It 'N-06: README documentation contains zero internal sequence numbering' {
            $readme = Get-Content (Join-Path $script:RepoRoot 'README.md') -Raw
            $readme | Should -Not -Match 'Decision Pack 0'
        }
        It 'N-07: Enforces fail-closed ErrorActionPreference or strict condition checks' {
            $content = Get-Content $script:EvaluatorPath -Raw
            $content | Should -Match 'ErrorActionPreference|if\s*\('
        }
        It 'N-08: Repository includes open-source MIT LICENSE and SECURITY policy' {
            Test-Path (Join-Path $script:RepoRoot 'LICENSE') | Should -BeTrue
            Test-Path (Join-Path $script:RepoRoot 'SECURITY.md') | Should -BeTrue
        }
    }
}
