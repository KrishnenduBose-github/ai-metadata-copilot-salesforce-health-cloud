# AI Metadata Insights Deployment Receipt

**Date:** 2026-12-05

## Deployments

- Initial feature commit: `c16b1f4`; Salesforce job `0Afaj00000u1OXtCAM` succeeded with 226/226 Apex tests passing.
- Gemini default update: Salesforce job `0Afaj00000u1luHCAQ` succeeded; 226/226 Apex tests passed. `MetadataAiInsightService` coverage was 414/487 lines (85%).
- LWC verification: `npm run test:lwc` passed 4 suites and 48/48 tests.

## Read-Only Live Verification

- Default-model Search and Optimize requests omitted the `model` key. Both returned `available=true` with `gemini-3.5-flash-lite`.
- Search, Impact, Security, and Optimize all returned available with `gemini-3.5-flash-lite`. Search inspected 8 references with Unknown coverage; Impact inspected 30 nodes and 40 edges with an incomplete graph; Security returned 1 finding; Optimize inspected 0 sanitized findings and retained Unknown unused-candidate coverage.
- Every smoke transaction used 0 DML. The published generation remained `a0Caj000039xm0IEAQ`, `paused=false` before and after.
- The API key was entered by the user; no key or resolved secret value was inspected, logged, or stored. No evidence capture, refresh, or record changes were performed.
