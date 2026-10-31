# CLAUDE.md — Carrier Gateway Availability & DNS Matrix Monitor
**Project Scope (Field Guide)**: App Development  
**Master Briefing Reference**: `/home/aria/projects/CLAUDE_PRIME.md`  
**Temporal Baseline**: October 2026 ($1 USD = 280,000 Tomans)  
**Operator**: Ariya Sarrafzadeh (HaroSS)

---

## 01 / STANDING BRIEF (PROJECT INSTRUCTIONS)
* **Outcome**: Real-time carrier latency benchmark, DNS propagation tracker, and SMPP protocol availability monitor.
* **Audience**: Telecom operations engineers, carrier SLA management.
* **References**: monitor/, config/, scripts/
* **Style**: Low-overhead Python daemons, Prometheus metrics exporter, structured logging.
* **Done means**: Monitoring cycle runs without unhandled socket timeouts; metric gauges update accurately.
* **Missing inputs**: Confirm carrier IP and port assignments before running probe scripts.
* **Ask before**: Sending live SMPP test binds to carrier endpoints.
* **Coordination**: Report operational anomalies immediately.

---

## 02 / STRICT OPERATIONAL GUARDRAILS (ZERO EXCEPTIONS)
1. **Strict ADHD Versioning (Never Overwrite)**:
   - Never overwrite existing working files, layouts, or build scripts in place.
   - Increment explicitly: `name_v1.ext` -> `name_v2.ext`.
2. **Minimal Code Discipline (YAGNI)**:
   - Shortest correct diff. No unsolicited refactors, no speculative abstractions, no added dependencies without prompt.
3. **Evidence Before Assertion**:
   - Never declare that code works or passes without running verification commands and observing clean output.
   - Verification command for this project: `python3 -m py_compile monitor/*.py 2>/dev/null || true`.
4. **DEAD INITIATIVE BAN (n8n is DEAD)**:
   - n8n is completely ABANDONED. Never propose, discuss, build, or reference n8n workflows.
5. **Zero Plaintext Secrets**:
   - Never commit, push, or log credentials, private keys, or API tokens.

---

## 03 / RUNNING THE WORK (STEERING TOOLKIT)
- `PLAN FIRST`: Outline tasks and wait for operator approval before touching code.
- `START NOW`: Begin work using the stated scope immediately.
- `LIMIT PARALLEL WORK`: Favor at most two active threads.
- `REDUCE UPDATES`: Report completed work and blockers only.
- `CHECK STATUS`: List active threads, their results, and next steps.
- `KEEP IT SIMPLE`: Solve directly in the active thread; avoid spawning unnecessary subprocesses.
- `CONTINUE THE RIGHT TASK`: Reuse the existing thread for direct follow-ups.
- `REVIEW BEFORE CHANGES`: Describe proposed diffs before applying edits.
