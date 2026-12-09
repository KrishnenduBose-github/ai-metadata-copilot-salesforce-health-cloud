# Salesforce Metadata Navigator: Simple Project Walkthrough

This guide explains the current local project in plain language. It is meant to help you learn the project and present it to a manager. It separates what the code is designed to do from what was enabled in the last recorded pilot.

## The 30-second explanation

Salesforce has a lot of hidden building blocks: code, fields, workflows, access rules, and release settings. This project gives administrators one place to look up those building blocks, see how they connect, check who can access sensitive fields, and compare saved versions before a release.

The app gathers evidence from Salesforce, checks that the evidence is safe to use, and then shows it in a guided workspace. It helps people understand a change before they make it. The Deploy tab advises and compares; it does not deploy changes into Salesforce.

## A simple picture to remember

Think of a Salesforce organization as a very large library.

- A Salesforce **org** is the library.
- **Metadata** is the library's instructions and catalog: code, fields, flows, and configuration.
- A **reference** is a note saying, "This piece of code mentions that field."
- **Search** finds those notes.
- **Impact** draws a map of connected pieces.
- An **evidence generation** is one checked, dated edition of the catalog.
- **Unknown coverage** means some shelves were not checked. Finding no note does not prove that nothing is there.
- A **snapshot** is a saved picture used to compare two points in time.

That last distinction matters: the app can show references it found, but it must not call a field unused or a change completely safe when parts of the library are still unchecked.

## What happens, step by step

1. **The user opens the workspace.** The page checks evidence and health status. Opening the page does not start a scan or change data.
2. **An authorized administrator requests a refresh.** The app checks configuration, permissions, and storage capacity first.
3. **Salesforce is read.** Apex uses the `SalesforceTooling` Named Credential to ask Salesforce for supported metadata summaries and definitions.
4. **The app names each thing consistently.** It records what kind of metadata it is, its qualified name, its namespace, and its owning object when needed.
5. **The app records relationships.** It distinguishes stronger, structured relationships from text matches and uncertain cases.
6. **The new evidence is staged and checked.** The background work checks pages, counts, identities, source changes, saved receipts, and capacity. Large evidence is packed into storage-safe pieces.
7. **A complete result is published as one generation.** The current pointer moves only after verification. If a run fails, the previous published generation is preserved.
8. **A user searches or explores that generation.** Results are paged and stay tied to the same generation, so one screen does not quietly mix old and new evidence.

The supported source types in the evidence pipeline are Apex classes, Flows, and custom fields, with object records used to resolve field owners. This is useful coverage, but it is not a promise that every possible Salesforce metadata type or every dynamic reference has been understood.

## Each workspace feature

| Screen | What the user does | What the app does | What to say about the result |
| --- | --- | --- | --- |
| **Home** | Chooses a task. | Shows the available workspaces and current evidence status. | Nothing starts automatically when a screen is opened. |
| **Search** | Chooses an object or field, then searches. Filters can narrow source type and relationship type. | Reads direct references from the current evidence generation when configured; older history is clearly marked unverified. It returns pages and shows the matching component and evidence snippet. | A result is a reference the app observed. No result is only meaningful if the relevant coverage is known to be complete. |
| **Impact** | Selects a target, chooses graph depth and direction, and analyzes it. | Builds a bounded graph from the current evidence generation when configured; an older-history fallback is marked incomplete. It labels evidence strength and lets the user inspect a node or open it in Search. | It helps identify what to inspect next. It is not proof that every possible impact was found. |
| **Security** | Enters a sensitive field or other supported scope and runs an audit. | Applies configured sensitive-field rules, checks field access, permission sets, profiles, and sharing risks, then returns findings. | It is a useful audit aid, not a compliance certificate or proof that an empty result is safe. |
| **Deploy** | Selects or captures two saved snapshots and compares them. | Checks snapshot eligibility, compares component presence and checksums, and prepares readiness, findings, rollback guidance, and test guidance. | It does not run a Salesforce deployment. A readiness score is advice about the selected comparison, not release approval. |
| **Optimize** | Runs the available scan. | Checks for issues such as hardcoded IDs, duplicate or overlapping Flows, risky trigger patterns, and possible unused metadata. | Unused metadata stays unavailable or marked unknown when coverage is incomplete. A finding is a candidate for human review, not an instruction to delete. |
| **Admin** | Checks status and history; an authorized admin can request, pause, or recover work when allowed. | Shows the current generation, last verified time, stage, errors, capacity checks, and diagnostics. | Refresh is an explicit administrative action. A queued run is not the same as a verified published result. |
| **Documentation** | Calls the documentation action through an Apex caller. | Builds technical and business summaries from stored metadata and can save a request. | The service exists in Apex, but the current redesigned workspace does not have a Documentation tab. |

### Search and Impact in kid-simple terms

- **Search asks:** "Where is this field mentioned?" It returns a list.
- **Impact asks:** "What is connected to this field, and what else might I need to inspect?" It returns a map.

In the graph, solid lines mean a structured relationship, dashed lines mean a text match, and dotted lines mean an inferred relationship. Text matches are weaker: code may mention a name without truly depending on that exact field.

### What “AI Metadata Copilot” means here

The workspace now offers two optional, read-only AI paths on Search, Impact, Security, and Optimize results:

- **Live In-App AI Insights** sends bounded metadata evidence from Apex to the configured `MetadataAiProvider` Named Credential. It defaults to Google Gemini `gemini-3.5-flash-lite`; an administrator can point the credential at OpenAI-compatible providers such as OpenAI or Groq, or choose the Anthropic format, without changing application code. The service uses the current verified evidence generation when available and labels legacy history as unverified with Unknown coverage. It performs 0 DML and its answers are advisory.
- **Grounded Brief handoff** builds a guarded brief that can be copied or launched to Claude Web or ChatGPT Web. It carries grounding rules and does not include raw source code.

Review each provider's current data-use terms and your organization's policy before sending organization-specific metadata to an external free-tier provider. Never send PHI or patient records. AI output does not prove complete impact, compliance, or deletion safety. Agentforce and Prompt Builder can also be connected using the supplied Apex actions, but their org-specific topics and prompts are not automatically created by this repository.

## How to find your way around the files

### At the top of the repository

| File or folder | Plain-English job |
| --- | --- |
| `sfdx-project.json` | Tells Salesforce CLI that `force-app` is the deployable source and sets the Salesforce API version. |
| `package.json` and `package-lock.json` | Pin the JavaScript test tooling used for Lightning Web Components. |
| `jest.config.js` | Tells Jest how to find and run the Lightning component tests. |
| `README.md` | Project overview, feature map, setup notes, and older instructions. Some operating instructions are historical; check the dated status documents linked below before a live demo. |
| `GLOSSARY.md` | Defines project words such as evidence, coverage, and generation. |
| `force-app/main/default/` | The Salesforce application: Apex, Lightning components, data definitions, permissions, configuration, and triggers. |
| `manifest/` | XML lists that select which Salesforce metadata is included in a particular deployment or review package. |
| `scripts/` | Local helpers for planning, estimating storage, checking schemas, and preparing evidence. A script name alone does not mean it should be run against an org. |
| `docs/` | Product plans, operating instructions, architecture decisions, validation reports, and dated pilot evidence. |
| `graphify-out/` | Generated code-map and analysis output. It helps inspect the repository but is not part of the Salesforce app. |

### The Lightning Web Components (the screens)

The screen files are in `force-app/main/default/lwc/`. Each component's HTML decides what appears, its JavaScript handles clicks and calls Apex, its CSS controls appearance, and its `*-meta.xml` file tells Salesforce where the component can be used.

| File | What it does |
| --- | --- |
| `aiMetadataCopilotWorkspace/aiMetadataCopilotWorkspace.html` | Lays out Home, Search, Impact, Security, Deploy, Optimize, and Admin. It contains buttons, inputs, result tables, the graph, status messages, and the target picker. |
| `aiMetadataCopilotWorkspace/aiMetadataCopilotWorkspace.js` | Owns the main screen state. It handles tab changes, validates inputs, calls Apex, loads more search results, refreshes status, polls active jobs, and connects Search results to Impact. |
| `metadataAiInsightsPanel/metadataAiInsightsPanel.html`, `.js`, `.css`, and `.js-meta.xml` | Shows live grounded insights and the guarded brief handoff beneath Search, Impact, Security, and Optimize results. |
| `metadataAiInsightsPanel/__tests__/metadataAiInsightsPanel.test.js` | Checks AI insight generation, provider settings, and grounded brief behavior. |
| `aiMetadataCopilotWorkspace/aiMetadataCopilotWorkspace.css` | Styles the workspace and its layouts. |
| `aiMetadataCopilotWorkspace/aiMetadataCopilotWorkspace.js-meta.xml` | Exposes the main workspace to Salesforce Lightning App Builder. |
| `aiMetadataCopilotWorkspace/__tests__/aiMetadataCopilotWorkspace.test.js` | Checks important main-workspace behavior using the LWC test environment. |
| `metadataTargetPicker/metadataTargetPicker.html` | Shows the object and field selection controls. |
| `metadataTargetPicker/metadataTargetPicker.js` | Loads searchable target choices from Apex, handles paging and typing, and keeps a selection tied to the evidence generation it came from. |
| `metadataTargetPicker/metadataTargetPicker.css` | Styles the picker. |
| `metadataTargetPicker/metadataTargetPicker.js-meta.xml` | Supplies Salesforce component metadata for the picker. |
| `metadataTargetPicker/__tests__/metadataTargetPicker.test.js` | Checks picker selection and loading behavior. |
| `metadataResultCards/metadataResultCards.html` | Defines the small-screen card version of results. |
| `metadataResultCards/metadataResultCards.js` | Converts table rows into cards on narrow screens. |
| `metadataResultCards/metadataResultCards.css` | Styles those result cards. |
| `metadataResultCards/metadataResultCards.js-meta.xml` | Supplies Salesforce component metadata for the result card component. |
| `metadataSelectionWire/metadataSelectionWire.js` | Safely reads JSON returned across the Lightning/Apex boundary for selected-target actions. It is a helper, not a visible screen. |
| `metadataSelectionWire/metadataSelectionWire.js-meta.xml` | Supplies Salesforce metadata for the helper module. |
| `metadataNavigator/metadataNavigator.html`, `.js`, `.css`, and `.js-meta.xml` | The earlier, smaller Search/Impact navigator. It remains in the project for compatibility and earlier flows; the current main workspace is `aiMetadataCopilotWorkspace`. |
| `metadataNavigator/__tests__/metadataNavigator.test.js` | Checks behavior of that earlier navigator. |

The `.js-meta.xml` files are configuration, not JavaScript logic. The `__tests__` files describe automated checks; they are not application screens.

### Apex files (the workers behind the screens)

Apex is Salesforce's server-side programming language. The main controller receives a screen request, then calls a smaller service for the real job. Each `.cls-meta.xml` beside a `.cls` file is Salesforce deployment/API metadata for that class; it does not contain a second copy of the class's business logic.

#### Screen entry points and request helpers

| Class file | Plain-English job |
| --- | --- |
| `AiMetadataCopilotController.cls` | Main front door for the redesigned workspace. It exposes Search, Impact, Security, Deploy, Optimize, health, evidence status, refresh, and admin actions to Lightning. |
| `MetadataAiInsightService.cls` | Builds bounded, server-side metadata context and calls the configured AI provider without saving prompts or answers. |
| `MetadataAiInsightServiceTest.cls` | Checks grounded insight behavior, provider handling, and read-only guardrails. |
| `AiAgentActionService.cls` | Chooses the service that handles a feature request and shapes results for the caller. It also coordinates optimization result saving. |
| `AiMetadataCopilotModels.cls` | Defines the request and response shapes passed between LWC, Apex, and optional Agentforce actions. |
| `MetadataNavigatorController.cls` | Front door for the earlier navigator and the object/field picker. |
| `MetadataTargetOption.cls` | Describes one object or field option in the picker. |
| `MetadataTargetPage.cls` | Describes one page of picker options, including status and the next-page cursor. |
| `AiGuardrailService.cls` | Applies safe-use rules to action requests. |
| `AiPromptGroundingService.cls` | Turns saved metadata into structured, grounded pieces that a caller can explain. |
| `AiResponseFormatter.cls` | Converts scores into readable severity labels. |
| `NaturalLanguageResolutionService.cls` | Tries to match a user's words to known metadata names and identifies ambiguous matches. |
| `MetadataNaturalLanguageAction.cls` | Makes catalog resolution callable from Salesforce Flow or Agentforce. |
| `MetadataLogger.cls` | Provides shared logging helpers for server-side work. |

#### Reading and indexing metadata

| Class file | Plain-English job |
| --- | --- |
| `MetadataToolingApiClient.cls` | Sends guarded, authenticated requests to Salesforce's Tooling API through the `SalesforceTooling` Named Credential. |
| `MetadataExtractionService.cls` | Reads supported metadata and turns raw Salesforce responses into a common internal shape. |
| `MetadataExtractionOrchestrator.cls` | Coordinates the older item-index refresh path and reports its result. |
| `MetadataNormalizationService.cls` | Cleans up and interprets search/impact inputs so services receive a consistent request. |
| `MetadataIndexerService.cls` | Saves metadata component rows into the older `Metadata_Item__c` index. |
| `MetadataUsageAnalyzerService.cls` | Looks for object/field references in indexed metadata and builds relationship rows for the older index. |
| `MetadataSearchService.cls` | Finds direct references and applies source-type and relationship filters; it uses generation-aware evidence when configured and labels historical reads otherwise. |
| `MetadataImpactAnalysisService.cls` | Summarizes how many direct matches exist, assigns an impact level, and saves an assessment. |
| `DependencyGraphService.cls` | Compatibility doorway for graph requests. It uses the current evidence graph when configured; otherwise it can show a bounded legacy graph with an explicit unverified warning. |
| `MetadataExplainabilityService.cls` | Builds plain summaries and recommendations from search and impact findings. |
| `MetadataHealthService.cls` | Reports whether the older index and related records appear healthy. |
| `MetadataSnapshotService.cls` | Older helper for saving and reading environment snapshots and component versions. |

Some older index classes remain because existing callers and saved history must be handled safely. The newer evidence reader is the current path for generation-aware Search and Impact.

#### Verified evidence and refresh

| Class file | Plain-English job |
| --- | --- |
| `MetadataUsageEvidence.cls` | Public service doorway for evidence status/history, target selection, Search, Impact, refresh, pause, and recovery. |
| `MetadataEvidenceAuthorization.cls` | Checks that a viewer or administrator is allowed to use the current org's evidence. |
| `MetadataEvidenceSource.cls` | Reads one page or one definition from the supported Tooling API metadata sources and checks org, user, and cursor consistency. |
| `MetadataEvidenceModel.cls` | Defines stable metadata identities, observations, relationships, canonical text, and digests. |
| `MetadataEvidenceCoverage.cls` | Records what was checked and what remains unknown; validates approved, narrowly scoped exceptions. |
| `MetadataEvidenceCapture.cls` | Runs the staged refresh. It stages, normalizes, analyzes, packs, verifies, and publishes a generation only when the checks pass. |
| `MetadataEvidenceBatch.cls` | Runs bounded pieces of the refresh in Salesforce background jobs. |
| `MetadataEvidenceStaging.cls` | Reads and validates temporary work records before they become published evidence. |
| `MetadataEvidencePacking.cls` | Packs and unpacks evidence without dropping details, and checks payload digests. |
| `MetadataEvidenceReader.cls` | Reads target choices and paged references from one compatible published generation. |
| `MetadataEvidenceGraph.cls` | Builds the current evidence-based Impact graph. |
| `MetadataEvidenceMonitor.cls` | Marks stalled work incomplete and releases ownership when needed; it does not silently retry a failed refresh. |
| `MetadataEvidenceGuard.cls` | Enforces allowed changes to evidence records when trusted internal code writes them. |
| `MetadataEvidenceFailedStaging.cls` | Lets an authorized administrator preview and remove a narrowly eligible failed staging batch after its contents are reviewed. |
| `MetadataEvidenceRetention.cls` | Handles retention of eligible, unreferenced evidence payloads under shared storage and reference checks. |
| `MetadataRefreshPlan.cls` | Builds and validates the planned metadata/capacity work before a refresh proceeds. |
| `MetadataRefreshPlannerSource.cls` | Supplies bounded, read-only source data to the refresh planner. |
| `MetadataRefreshPreparation.cls` | Performs preparation checks such as cleanup/planning/storage admission before capture. |
| `MetadataRefreshQueueable.cls` | Starts the next preparation step as a Salesforce background job. |
| `MetadataRefreshWorker.cls` | Runs the batch worker lifecycle for refresh preparation. |
| `MetadataRefreshWakeup.cls` | Wakes a preparation job when its scheduled next check arrives. |
| `MetadataEvidenceCoverageTest.cls` | Checks coverage and exception rules. |
| `MetadataEvidenceModelTest.cls` | Checks identity and evidence model rules. |
| `MetadataEvidenceSourceTest.cls` | Checks source query, paging, and identity behavior. |
| `MetadataEvidenceStagingTest.cls` | Checks staged data and receipt handling. |
| `MetadataEvidenceRetrievalTest.cls` | Checks evidence reading and pagination. |
| `MetadataEvidenceLifecycleTest.cls` | Checks refresh lifecycle, publication, pause, and failure behavior. |
| `MetadataRefreshStorageTest.cls` | Checks refresh preparation and storage rules. |

#### Snapshots and deployment comparison

| Class file | Plain-English job |
| --- | --- |
| `DeploymentWorkspaceService.cls` | Supplies the Deploy screen with snapshots, eligibility messages, and capture/compare actions. |
| `EnvironmentSnapshotService.cls` | Starts a capture of the current environment for comparison. |
| `MetadataSnapshotLifecycle.cls` | Owns the snapshot capture state machine, admission checks, background stages, and verified save. |
| `MetadataSnapshotBatch.cls` | Processes one bounded snapshot-capture stage in the background. |
| `MetadataSnapshotCleanup.cls` | Handles temporary work cleanup for its owned snapshot run. |
| `MetadataSnapshotReader.cls` | Reads and validates saved snapshots, compares them, and prepares safe summaries. |
| `MetadataSnapshotCodec.cls` | Packs and unpacks snapshot parts, creates digests, and validates snapshot formats. |
| `MetadataSnapshotGuard.cls` | Protects snapshot records and allowed lifecycle changes. |
| `MetadataCompareService.cls` | Compares two saved metadata snapshots to find added, removed, or changed components. |
| `DeploymentRiskAssessmentService.cls` | Turns comparison results into readiness and risk findings. |
| `DeploymentCompareQueueable.cls` | Runs deployment comparison work asynchronously. |
| `RollbackChecklistService.cls` | Builds a suggested rollback checklist from comparison findings. |
| `RegressionTestRecommendationService.cls` | Suggests tests or areas to retest based on changed or affected metadata. |
| `MetadataSnapshotStagesTest.cls` | Checks the separate steps in snapshot capture. |
| `MetadataSnapshotCodecTest.cls` | Checks snapshot packing and digest behavior. |
| `MetadataSnapshotLifecycleTest.cls` | Checks snapshot admission, lifecycle, and failure handling. |

#### Security, documentation, and optimization

| Class file | Plain-English job |
| --- | --- |
| `SecurityAuditOrchestrator.cls` | Coordinates the security audit and combines the individual checks. |
| `SensitiveDataClassificationService.cls` | Finds sensitive object/field targets from configured rules. |
| `FieldAccessAuditService.cls` | Checks field-level access and produces findings. |
| `PermissionSetExposureService.cls` | Finds permission sets that expose a requested field. |
| `ProfileExposureService.cls` | Finds profiles that expose a requested field. |
| `SharingRiskService.cls` | Adds sharing-related risk findings. |
| `SecurityAuditQueueable.cls` | Runs an audit as background work when required. |
| `MetadataDocumentationService.cls` | Builds technical and business summaries from indexed metadata. |
| `ReleaseNoteGenerationService.cls` | Turns metadata changes or findings into release-note style text. |
| `UnusedMetadataScanner.cls` | Looks for possible unused items; it must stop or say unknown if coverage is not strong enough. |
| `DuplicateFlowScanner.cls` | Flags Flows that appear duplicated or overlapping. |
| `HardcodedIdScanner.cls` | Looks for Salesforce IDs written directly into code or metadata. |
| `TriggerRiskScanner.cls` | Looks for trigger patterns that may create operational risk. |
| `OptimizationScanQueueable.cls` | Runs optimization checks in the background. |

#### Test support and demo data

| Class file | Plain-English job |
| --- | --- |
| `AiMetadataCopilotControllerTest.cls` | Main controller regression tests for the workspace actions. |
| `MetadataCopilotTestDataFactory.cls` | Builds repeatable fake metadata, evidence, and result records for Apex tests. |
| `ContactTestingField2UsageDemo.cls` | Sample Apex code that mentions a Contact test field so Search/Impact have a demonstration reference. |
| `MetadataStorageSafetyTest.cls` | Checks that storage protections and read-only safety rules hold. |
| `MetadataEvidence*Test.cls`, `MetadataRefreshStorageTest.cls`, and `MetadataSnapshot*Test.cls` | The named evidence, refresh, and snapshot test classes above verify individual server-side behaviors. |

#### Storage, capacity, and legacy-history helpers

| Class file | Plain-English job |
| --- | --- |
| `MetadataStorageBudget.cls` | Checks org storage, records measured capacity information, and coordinates snapshot/storage reservations and reconciliation. |
| `MetadataRetentionService.cls` | Estimates record storage and applies admission/reserve rules before generated records are saved. |
| `MetadataStorageUtility.cls` | Recognizes Salesforce storage-limit failures so the app can report them clearly. |
| `MetadataLegacyRetirement.cls` | Previews and reviews batches of old legacy records; removal requires explicit admin action and a digest that still matches the reviewed records. |

### Salesforce data definitions and guardrails

Files in `force-app/main/default/objects/` define Salesforce objects and their fields. Each `<Object>/<Object>.object-meta.xml` file defines the object. Each `fields/<Field>.field-meta.xml` defines one field's type, label, and rules. These field files repeat the same pattern, so the folder and file name tell you which field is being described.

| Object | Simple meaning |
| --- | --- |
| `Metadata_Item__c` | Older catalog row for one metadata component. Existing rows are historical evidence and must not be treated as newly verified just because they exist. |
| `Metadata_Usage__c` | Older saved relationship/reference row. Existing rows are retained as unverified history. |
| `Metadata_Evidence_Control__c` | Per-org evidence settings and pointers, such as pause state, active run, and current generation. |
| `Metadata_Evidence_Run__c` | One attempt to refresh evidence, with stage and outcome. |
| `Metadata_Evidence_Generation__c` | One complete evidence edition, with verification and publication information. |
| `Metadata_Evidence_Part__c` | A packed chunk of staged or published evidence. |
| `Metadata_Evidence_Reference__c` | A pin that protects evidence still needed by another record or workflow. |
| `Metadata_Snapshot_Control__c` | Per-org settings and lock state for snapshot capture. |
| `Metadata_Snapshot_Run__c` | One snapshot capture attempt. |
| `Metadata_Snapshot_Part__c` | A temporary packed piece while a snapshot is being captured. |
| `Metadata_Snapshot__c` | A saved environment snapshot used for comparison. |
| `Metadata_Component_Version__c` | One component's saved version/checksum within the older snapshot format. |
| `Metadata_Storage_Reconciliation__c` | An auditable record of a storage measurement or reconciliation step. |
| `Impact_Assessment__c` | Saved summary of an Impact request. |
| `Security_Audit_Run__c` and `Security_Finding__c` | One security audit and the findings it produced. |
| `Deployment_Assessment__c` and `Deployment_Finding__c` | One comparison assessment and its findings. |
| `Documentation_Request__c` | Saved documentation-generation request and summaries. |
| `Optimization_Finding__c` | Saved optimization finding and recommendation. |
| `Contact.Testing_Field_2__c` | A standard Contact test field used by demo and validation examples. |

Custom metadata types in the same `objects/` folder are configuration templates: `Agent_Action_Config__mdt`, `Environment_Connection__mdt`, `Metadata_Type_Config__mdt`, `Risk_Scoring_Rule__mdt`, and `Sensitive_Field_Rule__mdt`. Records under `customMetadata/` fill in those templates. They configure action names, environment labels, supported metadata types, risk weights, and sensitive fields without hardcoding every rule in Apex.

The current configuration records are `Agent_Action_Config__mdt.Deployment_Assistant`, `Impact_Analysis`, `Metadata_Search`, `Optimization_Scan`, and `Security_Audit`; `Environment_Connection__mdt.Current_Sandbox` and `Previous_Snapshot`; and `Sensitive_Field_Rule__mdt.Account_CustomerPriority`, `Claim_Diagnosis`, `Contact_Email`, and `Member_Identifier`. Each matching `*.md-meta.xml` file supplies one Salesforce configuration record.

Permission sets under `permissionsets/` describe what users can read or run. The exact files are `AI_Metadata_Copilot_User`, `AI_Metadata_Copilot_Admin`, `AI_Metadata_Evidence_Viewer`, `AI_Metadata_Snapshot_Viewer`, and `AI_Metadata_Snapshot_Admin`. The custom permissions `Metadata_Copilot_Administrator` and `View_Metadata_Evidence` name special app capabilities. A permission set's presence in source does not mean it has been assigned to a real user.

The files under `triggers/` are safety guards. Each `.trigger` runs a small check before records change; its matching `.trigger-meta.xml` controls Salesforce deployment metadata. The trigger names are `MetadataEvidenceControlGuard`, `MetadataEvidenceGenerationGuard`, `MetadataEvidencePartGuard`, `MetadataEvidenceReferenceGuard`, `MetadataEvidenceRunGuard`, `MetadataSnapshotControlGuard`, `MetadataSnapshotRunGuard`, `MetadataSnapshotPartGuard`, `MetadataSnapshotPublicationGuard`, `MetadataSnapshotHistoryGuard`, `MetadataSnapshotAssessmentGuard`, `MetadataItemHistoryGuard`, `MetadataUsageHistoryGuard`, `MetadataComponentVersionHistoryGuard`, `ImpactAssessmentHistoryGuard`, `DeploymentAssessmentHistoryGuard`, `DeploymentFindingHistoryGuard`, and `MetadataStorageReconciliationGuard`. They protect evidence, snapshots, history, and saved findings; they are guardrails, not separate user screens.

## Docs, scripts, and deployment lists

| File or folder | What it is for |
| --- | --- |
| `docs/demo-runbook.md` | Walks through the demo and spells out what not to claim from uncertain evidence. |
| `docs/ai-poc-integration.md` | Explains Gemini/provider setup, the read-only AI paths, grounding limits, and validation steps. |
| `docs/mvp-blueprint.md` | Original short build plan and first-pass object/service design. |
| `docs/ui-redesign.md` | Design direction for the current guided workspace. |
| `docs/proposals/compact-snapshot-v1/ADMISSION.md` | Latest recorded disabled-pilot and snapshot-admission status. This is the best place to check the documented pilot state before speaking about live readiness. |
| `docs/evidence-operations-runbook.md` | Explains how refresh, monitoring, pause, capacity, coverage, security, and recovery are meant to work. |
| `docs/evidence-retrieval-contract.md` | Describes what the Tooling API reader promises and what it does not promise. |
| `docs/managed-refresh-storage.md` | Explains how the managed refresh/storage ledger and reconciliation fit together. |
| `docs/g0-recovery-runbook.md` | Lists backup and restore steps needed before a safe rollout. |
| `docs/storage-safety.md` | Records the earlier safety patch and why old refresh/cleanup instructions need care. |
| `docs/implementation-progress.md` | Long dated work log. Read the newest checkpoint first; older checkpoints describe earlier states. |
| `docs/adr/0001-...md` through `0004-...md` | Architecture decision records: why evidence is published together, why access is limited, how unknown owner exceptions are bounded, and how source receipts/capacity plans are packed. |
| `docs/proposals/` | Design proposals and review packets. A proposal is not automatically deployed code. |
| `docs/evidence/` | Sanitized validation/deployment receipts and reports. These are records of specific past checks, not a live status dashboard. |
| `docs/architecture/metadata-usage-evidence-architecture.md` | Main architecture explanation for evidence identity, coverage, relationships, and publication. |
| `docs/architecture/metadata-usage-evidence-decision-log.md` | Detailed record of the choices made while designing evidence capture and reading. |
| `docs/architecture/metadata-usage-evidence-feasibility-checklist.md` | Checklist of retrieval, security, storage, and rollout questions. |
| `docs/architecture/metadata-usage-evidence-implementation-plan.md` | Planned implementation sequence for the evidence system. |
| `docs/architecture/snapshot-lifecycle-architecture-specification.md` | Design rules for safe, separate deployment snapshot capture and comparison. |
| `scripts/model-evidence-storage.mjs` and `scripts/model-compact-snapshot-storage.mjs` | Local storage-estimation experiments; estimates are not Salesforce storage measurements. |
| `scripts/propose-evidence-schema.mjs` and `generate-compact-snapshot-schema.mjs` | Generate or inspect schema proposals. |
| `scripts/plan-packed-evidence.mjs` and `plan-packed-evidence.apex` | Build a bounded, read-only evidence/capacity plan for review. |
| `scripts/check-compact-snapshot-local.mjs` and `check-managed-refresh-local.mjs` | Local code/schema consistency checks; they do not prove a live Salesforce run. |
| `scripts/evidence-readonly-preflight.apex` | A read-only connectivity/access probe using the configured Named Credential. |
| `scripts/ui-preview.mjs` | Creates a local visual preview with simulated Salesforce responses. It is not a live Salesforce session. |
| `scripts/cleanup-storage.apex` | Despite its old name, the current script only reports storage counts and whether optional writes have headroom; it explicitly says deletion is disabled. |
| `scripts/retire-legacy-metadata.mjs` | Exports and verifies an archive, can inspect it, and has a separately gated retirement mode. Retirement can delete records, so it is not a demo command. |
| `scripts/lib/packed-evidence-plan.mjs` and its test | Reusable planner logic and its focused test. |
| `scripts/lib/legacy-archive.mjs` and its test | Reusable archive validation, deletion ordering, and checksum helpers. |
| `manifest/compact-snapshot-disabled-pilot.xml` | Selects the disabled Snapshot pilot package. |
| `manifest/evidence-failed-staging-cleanup.xml` | Selects the narrowly scoped failed-staging review/cleanup package. |
| `manifest/evidence-verification-receipts.xml` | Selects the evidence receipt change package. |
| `manifest/managed-refresh-storage.xml` | Selects the managed refresh/storage change package. |
| `manifest/storage-reconciliation.xml` | Selects the storage reconciliation change package. |

`force-app/main/default/staticresources/ManagedRefreshPlannerFixture.resource` is a small JSON fixture used by local/planner scenarios; its `.resource-meta.xml` describes how Salesforce stores that fixture. It is not a screen or live metadata catalog.

## What the last recorded pilot status says

The latest in-repository admission record is dated **8 November 2026**. It says a disabled pilot package was deployed to the named Developer Edition org, Evidence refresh was left paused, and the last published generation was preserved. A read-only check returned Search/Impact results from that generation, but Impact completeness was still false. Snapshot capture remained separately gated, and the record says a new evidence refresh was blocked pending API headroom checks and separate restart authorization.

This is a dated project record, not a live check of the org today. Before the meeting, check the current Salesforce org status with the project administrator. For the presentation, say the project has implemented these capabilities and safety controls, while pilot activation and production sign-offs are separate steps.

Other important limits:

- A verified generation can still have unknown coverage. “Verified” means the capture passed its checks, not that Salesforce has no other kinds of references.
- Dynamic code and unsupported metadata relationships may not be found.
- An optimization candidate is not automatically safe to delete.
- Snapshot capture depends on its own storage, permission, and administrator gates.
- Some README instructions describe the earlier workflow. The README itself warns that old refresh and cleanup instructions are historical; use the dated admission and demo-runbook records for the status story.

## A short script you can present

> Salesforce orgs contain many fields, code files, and automations. Before an administrator changes something, they need to know where it is used, what it connects to, who can access it, and whether a release introduces risk. This project brings those checks into one Salesforce workspace. It builds a checked catalog from supported Salesforce metadata, lets a user search references or explore a bounded impact map, audits sensitive-field access, and compares saved snapshots. It shows evidence strength and coverage limits so a missing match is not mistaken for proof of safety. The Deploy area gives guidance; it does not deploy changes. The pilot has separate refresh, storage, permission, and release gates, which we verify before enabling it in a real org.

## Suggested demo order

1. **Home:** Point to the evidence status and explain that opening the workspace does not start work.
2. **Search:** Pick a known field or object. Show the source component, relationship, snippet, and confidence.
3. **Impact:** Continue from the same target. Show the graph and explain solid versus dashed versus dotted evidence.
4. **Security:** Audit a configured sensitive field and explain one finding and its recommendation.
5. **Optimize:** Show available scan findings. If unused-metadata coverage is unknown, say so instead of calling something unused.
6. **AI Insights:** On a result, generate a live Gemini insight, then use **Copy Grounded Brief** to open Claude or ChatGPT Web. Explain that the answer is advisory and that Unknown coverage limits what it can conclude. Review provider terms and org policy before sharing organization-specific metadata with an external free-tier service; never send PHI or patient records.
7. **Deploy:** Explain that it compares saved snapshots and provides advice. If capture is blocked, show the blocker and explain the storage/permission gate.
8. **Admin:** Show pause/current-generation/history information. Do not start a refresh unless the administrator has checked current capacity and approved it.

If a screen has no usable evidence, use that as a clear explanation of the safety behavior: the app reports unavailable or unknown instead of pretending it has a complete answer.
