---
adr_id: ADR-0001
title: "Fail-Closed Pre-Flight Verification & Cross-Region Azure DR Circuit Breaker"
lifecycle_state: ACTIVE
status: "Ratified"
date: 2026-11-12
last_reviewed: 2026-11-29
owner_dept: Architecture
initiative_ref: PUBLIC-DR-COWORKER
supersedes: null
superseded_by: null
evolved_into: null
change_reason: "Active fail-closed pre-flight KQL replication-lag circuit breaker governing Azure Front Door cross-region failover."
summary: "Mandates deterministic Log Analytics KQL replication-lag and pre-flight policy verification before any cross-region Azure Front Door origin failover mutation."
---

# ADR-0001: Fail-Closed Pre-Flight Verification & Cross-Region Azure DR Circuit Breaker

## Context & Problem Statement
Blind HTTP health probes routinely trigger premature DNS or Azure Front Door origin cutovers during transient storage degradation while database replication queues lag behind, risking split-brain writes and unrecoverable RPO data loss.

## Ratified Decision
1. **Fail-Closed Pre-Flight Gate:** All cross-region failover state mutations must pass deterministic pre-flight policy evaluation in `src/Invoke-AutonomousDrPreFlight.ps1` and satisfy the 16-test Pester verification contract in `tests/Boundary-Verification.Tests.ps1`.
2. **Replication-Lag Circuit Breaker:** Enforce deterministic Log Analytics KQL replication-lag checks prior to any Azure Front Door origin cutover, governed by the Cross-Region RTO/RPO Countdown Matrix.
3. **Service Owner & Sign-Off Authority:** Principal Azure Infrastructure & Resilience Architect.

## Lifecycle Lineage & Evolution Notes
- **Current State:** `ACTIVE`
- **Why It Changed / Evolved:** Canonicalised into `docs/decisions/` with structured frontmatter on 2026-11-29 while keeping `docs/ADR-001-architectural-decision.md` intact for Pester contract compatibility.
