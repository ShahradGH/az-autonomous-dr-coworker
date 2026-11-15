# Autonomous Disaster Recovery: Cross-Region Azure Failover Co-Worker

[![Pester Verification](https://img.shields.io/badge/Pester%20Verification-34%2F34%20Passing-brightgreen.svg)](tests/DrPreFlight.Tests.ps1)
[![PowerShell 7.4+](https://img.shields.io/badge/PowerShell-7.4%2B-0078D4.svg)](src/Invoke-AutonomousDrPreFlight.ps1)
[![Microsoft Graph v2.x](https://img.shields.io/badge/Microsoft%20Graph-v2.x-5C2D91.svg)](graph/Send-ResilienceArchitectSignOff.ps1)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Enterprise-grade **PowerShell 7.4+**, **Azure AI Foundry**, and **Microsoft Graph v2.x** disaster recovery co-worker that prevents catastrophic cross-region split-brain failovers between UK South and UK West.

---

## 1. Executive & C-Suite Brief

### Business Risk: The Split-Brain Failover Trap
During a regional cloud degradation, premature automated failover is often more destructive than the outage itself. If Azure Front Door shifts ingress traffic to a standby region while **Cosmos DB replication lag exceeds the 30-second RPO ceiling** or **Private DNS Zone VNet links are asymmetric**, the enterprise suffers silent data loss and split-brain writes—violating FCA, DORA, and ISO 22301 operational resilience mandates.

### ROI & Compliance Impact
- **Zero Unauthorised Cutovers:** Enforces a deterministic `HOLD_FOR_RESILIENCE_ARCHITECT_SIGN_OFF` gate requiring cryptographic MFA dual-signature in Microsoft Teams.
- **Automated Split-Brain Veto:** Blocks cutover (`VETO_FAILOVER_SPLIT_BRAIN_RISK` / `VETO_RPO_BREACH`) when RPO lag or DNS symmetry fails.
- **Zero Declarative IaC Drift:** All control-plane telemetry queries and Graph v2.x sign-off cards execute via modular PowerShell 7.4+ (`Invoke-AzRestMethod` & `Invoke-MgGraphRequest`).

---

## 2. Chief Architect & Engineer Blueprint

| Control Plane | Component | Epistemic & Operational Boundary |
| :--- | :--- | :--- |
| **Telemetry Pre-Flight** | `src/Invoke-AutonomousDrPreFlight.ps1` | Queries Azure Monitor `ReplicationLatency` via `Invoke-AzRestMethod`; vetoes lag `> 30s` or DNS asymmetry |
| **AI Risk Sentinel** | `ai/Invoke-DrPreFlightRiskAgent.ps1` | Evaluates incident telemetry via Azure AI Foundry (`-UseLiveFoundry`) or deterministic offline fallback; abstains below `0.80` confidence |
| **Human Sovereign Gate** | `graph/Send-ResilienceArchitectSignOff.ps1` | Posts MFA dual-signature Adaptive Card to Microsoft Teams via Graph v2.x (`Invoke-MgGraphRequest`) |
| **KQL Observability** | `queries/ReplicationLag-PreFlight.kql` & `PrivateDns-SplitBrain.kql` | Correlates replication queue backlog and DNS resolution anomalies across RFC 1918 spokes |

![DR Failover Topology](diagrams/004-azure-stencil-dr-failover-topology.png)

![Cross-Region Failover Flow](diagrams/004-azure-stencil-cross-region-failover-flow.png)

---

## 3. AI Subcomponent & Pilot Grafting Guide

```powershell
# 1. Run all 34 Pester 6.x verification tests (DrPreFlight + Boundary-Verification)
Import-Module Pester -MinimumVersion 6.0
Invoke-Pester -Path ./tests -Output Detailed

# 2. Run the Foundry AI DR Risk Agent against a simulated UK South incident
. ./ai/Invoke-DrPreFlightRiskAgent.ps1
Invoke-DrPreFlightRiskAgent `
    -IncidentId 'INC-UKS-0412' `
    -CosmosReplicationLagSeconds 38.4 `
    -PrivateDnsSpokeSymmetric $true `
    -OperatorNotes 'Regional fibre cut causing replication backlog.'

# 3. Run live against Azure AI Foundry (set AZURE_AI_FOUNDRY_ENDPOINT & AZURE_AI_FOUNDRY_API_KEY)
Invoke-DrPreFlightRiskAgent -IncidentId 'INC-UKS-0412' -CosmosReplicationLagSeconds 11.2 -PrivateDnsSpokeSymmetric $true -UseLiveFoundry
```

---

## 4. Microsoft Learn Primary References

1. [Azure Cross-Region Replication Overview](https://learn.microsoft.com/en-us/azure/reliability/cross-region-replication-azure) — Designing RPO/RTO boundaries across paired Azure regions.
2. [Azure Cosmos DB Consistency Levels](https://learn.microsoft.com/en-us/azure/cosmos-db/consistency-levels) — Understanding bounded staleness and replication lag during failover.
3. [Azure Front Door Routing Methods](https://learn.microsoft.com/en-us/azure/frontdoor/front-door-routing-methods) — Priority and health-probe-based cross-region traffic shifting.
4. [Send Channel Messages in Microsoft Teams (Microsoft Graph)](https://learn.microsoft.com/en-us/graph/api/channel-post-messages) — Dispatching MFA dual-signature Adaptive Cards via Graph v2.x.

---
- **Author:** Shahrad Alerasoul — *Principal Azure Infrastructure & Platform Architect*
- **License:** MIT License
