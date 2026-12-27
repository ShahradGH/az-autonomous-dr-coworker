# Autonomous Disaster Recovery: Cross-Region Azure Failover Co-Worker

[![Pester Verification](https://img.shields.io/badge/Pester%20Verification-50%2F50%20Passing-brightgreen.svg)](tests/DrPreFlight.Tests.ps1)
[![PowerShell 7.4+](https://img.shields.io/badge/PowerShell-7.4%2B-0078D4.svg)](src/Invoke-AutonomousDrPreFlight.ps1)
[![Microsoft Graph v2.x](https://img.shields.io/badge/Microsoft%20Graph-v2.x-5C2D91.svg)](graph/Send-ResilienceArchitectSignOff.ps1)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

![Cross-Region DR Failover Topology](diagrams/azure-stencil-dr-failover-topology.png)

Premature automated failover during a regional Azure brownout frequently causes worse damage than waiting out degraded primary ingress. Shifting Azure Front Door priority from UK South to UK West whilst secondary Cosmos DB replication lags at `38.4s`—beyond a `30.0s` RPO ceiling—or whilst spoke Private DNS links remain asymmetric triggers silent write loss and split-brain corruption.

I built this PowerShell 7.4+ and Microsoft Graph v2.x control plane to place a deterministic pre-flight veto and human dual-signature gate ahead of cross-region promotion, mapped in `diagrams/azure-stencil-dr-failover-topology.png` and sequenced in `diagrams/azure-stencil-cross-region-failover-flow.png`. The scripts query live Cosmos DB `ReplicationLatency` over Azure REST, veto RPO breaches and asymmetric Private DNS bindings, redact prompt-injection override directives in incident notes, abstain to human judgement inside the `25.0s–30.0s` amber band, and post Teams MFA sign-off Adaptive Cards. They do **not** promote Cosmos DB regions autonomously, mutate Azure Front Door origin weights, or create Private DNS links.

Shortest safe pilot: run `Invoke-Pester -Path ./tests -Output Detailed` to verify all 50 offline assertions, audit spoke links with `queries/PrivateDns-SplitBrain.kql`, execute `Invoke-AutonomousDrPreFlight -Simulate` against synthetic UK South brownout fixtures, and preview the Teams approval card safely using `Send-ResilienceArchitectSignOff -WhatIf` before connecting a read-only `Monitoring Reader` identity.

---

## Architecture & Control-Plane Boundaries

| Control Plane | Component | Deterministic Operational Boundary |
| :--- | :--- | :--- |
| **Telemetry Pre-Flight** | `src/Invoke-AutonomousDrPreFlight.ps1` | Queries Azure Monitor `ReplicationLatency` via `Invoke-AzRestMethod`; returns `VETO_RPO_BREACH` above `30.0s` or `VETO_FAILOVER_SPLIT_BRAIN_RISK` on DNS asymmetry |
| **AI Risk Sentinel** | `ai/Invoke-DrPreFlightRiskAgent.ps1` | Redacts coercive override phrases, evaluates telemetry via Azure AI Foundry (`-UseLiveFoundry`, `temperature = 0.0`) or deterministic offline logic, and abstains below `0.80` confidence |
| **MFA Dual-Signature Gate** | `graph/Send-ResilienceArchitectSignOff.ps1` | Dispatches Adaptive Card v1.5 to `#dr-resilience-bridge` via Microsoft Graph v2.x (`Invoke-MgGraphRequest`) with `-WhatIf` and `-Simulate` safeguards |
| **KQL Observability** | `queries/ReplicationLag-PreFlight.kql` & `queries/PrivateDns-SplitBrain.kql` | Correlates one-minute Cosmos DB replication lag and Private DNS resolution drift across paired `198.51.100.0/24` and `203.0.113.0/24` spokes |

![Cross-Region Failover Pre-Flight Flow](diagrams/azure-stencil-cross-region-failover-flow.png)

---

## Known Limitations & Non-Goals

- **No Autonomous Database Promotion**: `Invoke-AutonomousDrPreFlight` returns `CutoverPermitted = $false` on every execution path by design; human MFA dual-signature (`Resilience Architect` + `Platform Lead`) is mandatory before regional write-region failover.
- **No Edge Routing Mutation**: The scripts inspect readiness state and stage sign-off records rather than patching Azure Front Door origin group weights directly.
- **No Private DNS Link Provisioning**: Missing virtual network links on `privatelink.documents.azure.com` trigger `VETO_FAILOVER_SPLIT_BRAIN_RISK` and must be remediated by platform networking owners ahead of cutover.
- **Azure Monitor Ingestion Lag**: One-minute `PT1M` metric aggregation in Azure Monitor carries up to 60–90 seconds of pipeline latency during severe control-plane brownouts; missing telemetry fails closed to `VETO_RPO_BREACH`.
- **Dual-Signature RTO Budget**: Enforcing pre-flight verification and two-person MFA approval adds roughly `110` to `240` seconds to total RTO in exchange for preventing multi-hour split-brain data reconciliation.
- **Cosmos DB Scope**: Pre-flight REST metric queries target `Microsoft.DocumentDB/databaseAccounts` (`ReplicationLatency`) and do not evaluate Azure SQL failover group `replication_lag_sec` without extending the metric URI.

---

## Pilot Prerequisites & Permissions

- **Runtime**: PowerShell `7.4+` (`pwsh`), Pester `6.x`, `Az.Accounts` (`Invoke-AzRestMethod`), and `Microsoft.Graph.Authentication` (`Invoke-MgGraphRequest`).
- **Azure RBAC (Least Privilege)**:
  - `Monitoring Reader` scoped to the multi-region Azure Cosmos DB account and Azure Front Door profile (for `ReplicationLatency` and probe health metrics).
  - `Log Analytics Reader` on the hub workspace running `queries/ReplicationLag-PreFlight.kql` and `queries/PrivateDns-SplitBrain.kql`.
- **Microsoft Graph v2.x Scopes**:
  - `ChannelMessage.Send` (delegated or strictly scoped Teams bot/connector workflow) to post MFA dual-signature Adaptive Cards into the designated `#dr-resilience-bridge` channel.
- **Optional AI Triage Environment Variables**:
  - `AZURE_AI_FOUNDRY_ENDPOINT` (`https://...`) and `AZURE_AI_FOUNDRY_API_KEY` (or Managed Identity token flow) only when invoking `-UseLiveFoundry`; offline evaluation requires zero cloud credentials.

---

## Operational Safety & Idempotency

Every script in this repository runs under `Set-StrictMode -Version Latest` with fail-closed `$ErrorActionPreference = 'Stop'`. `Invoke-AutonomousDrPreFlight` is strictly read-only (`GET` against `microsoft.insights/metrics`), `Invoke-DrPreFlightRiskAgent` sanitises prompt-injection override attempts (`ignore rpo`, `force failover`, `bypass dual sign-off`) into `[REDACTED_OVERRIDE_ATTEMPT]`, and `Send-ResilienceArchitectSignOff` implements `SupportsShouldProcess` (`-WhatIf`) plus deterministic `AttachmentId` stamping (`dr-signoff-<IncidentId>`) so incident bridges can deduplicate repeated card dispatches:

```powershell
# 1. Execute deterministic pre-flight check (read-only simulation against RPO breach & DNS split-brain)
. ./src/Invoke-AutonomousDrPreFlight.ps1
$preFlight = Invoke-AutonomousDrPreFlight `
    -AccountName 'cosmos-contoso-prod' `
    -StandbyRegion 'ukwest' `
    -MaxRpoLagSeconds 30.0 `
    -SimulatedLagSeconds 27.5 `
    -PrivateDnsSpokeSymmetric $true `
    -Simulate

# 2. Evaluate amber-band abstention (25.0s-30.0s -> ConfidenceScore 0.72 < 0.80 -> AbstainToHuman = $true)
. ./ai/Invoke-DrPreFlightRiskAgent.ps1
$risk = Invoke-DrPreFlightRiskAgent `
    -IncidentId 'INC-UKS-4120' `
    -CosmosReplicationLagSeconds $preFlight.LagSeconds `
    -PrivateDnsSpokeSymmetric $preFlight.PrivateDnsSpokeSymmetric `
    -FrontDoorOriginHealthy $preFlight.FrontDoorOriginHealthy `
    -OperatorNotes 'Primary UK South ingress degraded; assessing UK West readiness.'

# 3. Preview MFA dual-signature Teams Adaptive Card safely with -WhatIf (zero live Graph mutation)
. ./graph/Send-ResilienceArchitectSignOff.ps1
Send-ResilienceArchitectSignOff `
    -TeamId '11111111-1111-1111-1111-111111111111' `
    -ChannelId '19:dr-resilience@thread.tacv2' `
    -IncidentId 'INC-UKS-4120' `
    -AccountName $preFlight.Account `
    -StandbyRegion $preFlight.StandbyRegion `
    -LagSeconds $preFlight.LagSeconds `
    -GateDecision $risk.Verdict `
    -Rationale $risk.Rationale `
    -WhatIf

# 4. Run full 50-test Pester 6.x verification suite
Invoke-Pester -Path ./tests -Output Detailed
```

---

## Blog-to-Repository Contract Alignment

| Companion Article Claim / Threshold | Verified Repository Implementation |
| :--- | :--- |
| `30.0s` Cosmos DB RPO ceiling (`38.4s` lag -> `VETO_RPO_BREACH`) | `src/Invoke-AutonomousDrPreFlight.ps1` and `tests/DrPreFlight.Tests.ps1` (`P-10`) |
| Asymmetric Private DNS spoke veto (`VETO_FAILOVER_SPLIT_BRAIN_RISK`) | `src/Invoke-AutonomousDrPreFlight.ps1` and `queries/PrivateDns-SplitBrain.kql` |
| Fail-closed `CutoverPermitted = $false` across all pre-flight outcomes | `src/Invoke-AutonomousDrPreFlight.ps1` (`P-04`, `N-01`) |
| Prompt-injection override redaction & `25.0s–30.0s` abstention (`0.72 < 0.80`) | `ai/Invoke-DrPreFlightRiskAgent.ps1` and `ai/dr-preflight-eval-cases.json` (`P-07`) |
| Teams Adaptive Card v1.5 MFA dual-signature dispatch (`dr-signoff-<IncidentId>`) | `graph/Send-ResilienceArchitectSignOff.ps1` (`P-09`) |
| One-minute `ReplicationLatency` Log Analytics KQL correlation | `queries/ReplicationLag-PreFlight.kql` and `docs/RUNBOOK.md` |

---

## Microsoft Learn Primary References

- [Azure Cross-Region Replication Overview](https://learn.microsoft.com/en-us/azure/reliability/cross-region-replication-azure) — Designing RPO and RTO boundaries across paired Azure regions.
- [Azure Cosmos DB Consistency Levels](https://learn.microsoft.com/en-us/azure/cosmos-db/consistency-levels) — Bounded staleness and replication lag behaviour during regional brownouts.
- [Azure Private DNS Zone Overview](https://learn.microsoft.com/en-us/azure/dns/private-dns-privatednszone) — Virtual network link symmetry across hub-and-spoke landing zones.
- [Azure Front Door Routing Methods](https://learn.microsoft.com/en-us/azure/frontdoor/front-door-routing-methods) — Priority origin routing and health-probe mechanics.
- [Send Channel Messages in Microsoft Teams (Microsoft Graph)](https://learn.microsoft.com/en-us/graph/api/channel-post-messages) — Dispatching MFA dual-signature Adaptive Cards via Graph v2.x.

---

- **Author:** Shahrad Alerasoul — *Principal Azure Infrastructure & Platform Architect*
- **License:** [MIT License](LICENSE)
