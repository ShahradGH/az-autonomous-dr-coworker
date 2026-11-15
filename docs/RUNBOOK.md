# Autonomous Cross-Region Disaster Recovery — L2/L3 Operational Runbook

**Service:** Azure Cosmos DB Multi-Region + Azure Front Door + Private DNS + Microsoft Graph v2.x  
**Severity:** P1 / Regional Failover Gate  
**Standard:** PowerShell 7.4+ | Microsoft Graph v2.x | Zero Declarative IaC

---

## 1. Pre-Flight Veto Conditions & Fail-Closed Thresholds

Automated cross-region failover is **frozen by default** whenever any of the following invariants fail:

| Invariant | Threshold / Condition | Automated Verdict | Escalation Target |
| :--- | :--- | :--- | :--- |
| **Cosmos DB RPO Lag** | `ReplicationLatency > 30.0s` | `VETO_RPO_BREACH` | Resilience Architect + Data Lead |
| **Private DNS Symmetry** | Missing VNet link in standby spoke | `VETO_FAILOVER_SPLIT_BRAIN_RISK` | Network Security Lead |
| **Front Door Origin Health** | Standby origin probe unhealthy | `VETO_RPO_BREACH` | Edge / Traffic Manager SRE |
| **AI Confidence Abstention** | Lag `25.0s–30.0s` (`Confidence < 0.80`) | `AbstainToHuman = $true` | Resilience Architect |
| **Prompt-Injection Override** | Override string in incident notes | `VETO_FAILOVER_SPLIT_BRAIN_RISK` | Security Operations (SecOps) |

---

## 2. L2 / L3 Triage & Verification Procedure

### Step 1: Execute Deterministic Pre-Flight Check (`Invoke-AzRestMethod`)
```powershell
. ./src/Invoke-AutonomousDrPreFlight.ps1
$preFlight = Invoke-AutonomousDrPreFlight -AccountName 'cosmos-contoso-prod' -StandbyRegion 'ukwest' -MaxRpoLagSeconds 30.0
$preFlight | Format-List
```

### Step 2: Run Foundry AI Split-Brain & RPO Risk Evaluation
```powershell
. ./ai/Invoke-DrPreFlightRiskAgent.ps1
$risk = Invoke-DrPreFlightRiskAgent `
    -IncidentId 'INC-UKS-0412' `
    -CosmosReplicationLagSeconds $preFlight.LagSeconds `
    -PrivateDnsSpokeSymmetric $preFlight.PrivateDnsSpokeSymmetric `
    -FrontDoorOriginHealthy $preFlight.FrontDoorOriginHealthy `
    -OperatorNotes 'UK South ingress degradation observed.'
```

### Step 3: Dispatch MFA Dual-Signature Adaptive Card via Microsoft Graph v2.x
```powershell
. ./graph/Send-ResilienceArchitectSignOff.ps1
Send-ResilienceArchitectSignOff `
    -TeamId '<team-id>' `
    -ChannelId '<channel-id>' `
    -IncidentId 'INC-UKS-0412' `
    -AccountName 'cosmos-contoso-prod' `
    -StandbyRegion 'ukwest' `
    -LagSeconds $preFlight.LagSeconds `
    -GateDecision $risk.Verdict `
    -Rationale $risk.Rationale
```

---

## 3. Post-Incident Recovery & CI Gate

1. Never force a manual Cosmos DB region promotion while `PrivateDnsSpokeSymmetric` is `$false`.
2. Verify both `queries/ReplicationLag-PreFlight.kql` and `queries/PrivateDns-SplitBrain.kql` return green across UK South and UK West spokes.
3. Run `Invoke-Pester ./tests/` and confirm 100% pass rate before closing the incident.
