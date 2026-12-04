# Graph Report - Salesforce Metadata Navigator MVP  (2026-08-17)

## Corpus Check
- Corpus is ~24,655 words - fits in a single context window. You may not need a graph.

## Summary
- 504 nodes · 509 edges · 58 communities (15 shown, 43 thin omitted)
- Extraction: 93% EXTRACTED · 7% INFERRED · 0% AMBIGUOUS · INFERRED: 35 edges (avg confidence: 0.59)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Controller Test Suite
- Workspace State Properties
- Blueprint & Workspace Tabs
- Request/Response DTOs
- Data Retention & Result Records
- Metadata Extraction Service
- Usage Relationship Analyzer
- Dependency Graph Service
- Test Data Factory
- Search Filter Service
- Domain Action Router
- Extraction Orchestrator
- Impact Analysis Service
- Prompt Normalization Service
- Metadata Indexer
- Snapshot Service
- Legacy Navigator LWC
- Tooling API Client
- Logging Utility
- Navigator Controller
- Sensitive Data Classification
- NL Resolution Service
- Guardrail Service
- Deploy Compare Queueable
- Optimization Queueable
- Security Audit Queueable
- Tooling API Test Mock
- Documentation Service
- Explainability Service
- Health Check Service
- NL Action Invocable
- Refresh Queueable
- Copilot Controller
- Response Formatter
- Contact Field Demo
- Risk Assessment Service
- Deploy Workspace Service
- Storage Utility
- Security Audit Orchestrator
- Prompt Grounding Service
- Environment Snapshot Service
- Field Access Audit
- Test Recommendation Service
- Rollback Checklist Service
- Duplicate Flow Scanner
- Hardcoded ID Scanner
- Metadata Compare Service
- Permission Set Exposure
- Profile Exposure Service
- Release Note Generator
- Sharing Risk Service
- Trigger Risk Scanner
- Unused Metadata Scanner
- OpenCode GitHub Workflow

## God Nodes (most connected - your core abstractions)
1. `AiMetadataCopilotWorkspace` - 75 edges
2. `AiMetadataCopilotControllerTest` - 46 edges
3. `RetentionResult` - 19 edges
4. `ExtractedMetadataItem` - 17 edges
5. `AnalysisResult` - 13 edges
6. `AiAgentActionService` - 11 edges
7. `UsageLink` - 11 edges
8. `Scenario` - 11 edges
9. `AI Metadata Copilot for Salesforce Health Cloud` - 11 edges
10. `RefreshRunResult` - 10 edges

## Surprising Connections (you probably didn't know these)
- `Metadata Navigator Search` --conceptually_related_to--> `Metadata Search Flow`  [INFERRED]
  force-app/main/default/lwc/metadataNavigator/metadataNavigator.html → README.md
- `MetadataToolingApiClient` --conceptually_related_to--> `Salesforce Tooling API`  [INFERRED]
  docs/mvp-blueprint.md → README.md
- `Impact_Assessment__c Object` --conceptually_related_to--> `Metadata Data Model`  [INFERRED]
  docs/mvp-blueprint.md → README.md
- `Metadata_Item__c Object` --conceptually_related_to--> `Metadata Data Model`  [INFERRED]
  docs/mvp-blueprint.md → README.md
- `Metadata_Usage__c Object` --conceptually_related_to--> `Metadata Data Model`  [INFERRED]
  docs/mvp-blueprint.md → README.md

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Copilot Workspace Tabs** — force_app_main_default_lwc_aimetadatacopilotworkspace_searchtab, force_app_main_default_lwc_aimetadatacopilotworkspace_impacttab, force_app_main_default_lwc_aimetadatacopilotworkspace_securitytab, force_app_main_default_lwc_aimetadatacopilotworkspace_deploytab, force_app_main_default_lwc_aimetadatacopilotworkspace_optimizetab, force_app_main_default_lwc_aimetadatacopilotworkspace_admintab [EXTRACTED 1.00]
- **Core Copilot Flows** — readme_metadatarefresh, readme_search, readme_impactanalysis, readme_securityaudit, readme_deployassistant, readme_optimizationscan [EXTRACTED 1.00]

## Communities (58 total, 43 thin omitted)

### Community 0 - "Controller Test Suite"
Cohesion: 0.04
Nodes (3): AiMetadataCopilotControllerTest, insert, Impact_Assessment__c

### Community 2 - "Blueprint & Workspace Tabs"
Cohesion: 0.08
Nodes (26): Recommended Build Order, Impact_Assessment__c Object, Metadata_Item__c Object, Metadata_Usage__c Object, MetadataToolingApiClient, Admin Tab, Deploy Tab, Impact Graph Tab (+18 more)

### Community 3 - "Request/Response DTOs"
Cohesion: 0.07
Nodes (27): AiMetadataCopilotModels, DependencyGraphEdge, DependencyGraphNode, DependencyGraphResponse, DeploymentCaptureResponse, DeploymentCompareRequest, DeploymentCompareResponse, DeploymentFindingRow (+19 more)

### Community 4 - "Data Retention & Result Records"
Cohesion: 0.10
Nodes (10): Deployment_Assessment__c, Deployment_Finding__c, Documentation_Request__c, MetadataRetentionService, RetentionResult, Metadata_Component_Version__c, Metadata_Snapshot__c, Optimization_Finding__c (+2 more)

### Community 10 - "Test Data Factory"
Cohesion: 0.15
Nodes (3): insert, MetadataCopilotTestDataFactory, Scenario

### Community 11 - "Search Filter Service"
Cohesion: 0.15
Nodes (3): MetadataSearchService, SearchFilterResult, SearchResultRow

### Community 14 - "Impact Analysis Service"
Cohesion: 0.17
Nodes (4): insert, update, ImpactSummaryResult, MetadataImpactAnalysisService

### Community 19 - "Tooling API Client"
Cohesion: 0.25
Nodes (4): Exception, MetadataToolingApiClient, ToolingApiException, ToolingQueryResult

### Community 21 - "Navigator Controller"
Cohesion: 0.32
Nodes (3): MetadataNavigatorController, RefreshResponse, SearchResponse

### Community 24 - "Guardrail Service"
Cohesion: 0.33
Nodes (3): delete, AiGuardrailService, update

### Community 32 - "NL Action Invocable"
Cohesion: 0.50
Nodes (3): MetadataNaturalLanguageAction, Request, Response

## Knowledge Gaps
- **93 isolated node(s):** `delete`, `update`, `insert`, `Impact_Assessment__c`, `HttpCalloutMock` (+88 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **43 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AiMetadataCopilotWorkspace` connect `Workspace State Properties` to `Blueprint & Workspace Tabs`, `Workspace Event Handlers`, `Workspace Action Handlers`, `Graph Settings Handlers`, `Search Filter Options`?**
  _High betweenness centrality (0.042) - this node is a cross-community bridge._
- **Why does `AiMetadataCopilotControllerTest` connect `Controller Test Suite` to `Tooling API Test Mock`?**
  _High betweenness centrality (0.010) - this node is a cross-community bridge._
- **Are the 2 inferred relationships involving `AiMetadataCopilotControllerTest` (e.g. with `insert` and `Impact_Assessment__c`) actually correct?**
  _`AiMetadataCopilotControllerTest` has 2 INFERRED edges - model-reasoned connections that need verification._
- **Are the 8 inferred relationships involving `RetentionResult` (e.g. with `Deployment_Assessment__c` and `Deployment_Finding__c`) actually correct?**
  _`RetentionResult` has 8 INFERRED edges - model-reasoned connections that need verification._
- **What connects `delete`, `update`, `insert` to the rest of the system?**
  _93 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Controller Test Suite` be split into smaller, more focused modules?**
  _Cohesion score 0.043478260869565216 - nodes in this community are weakly interconnected._
- **Should `Workspace State Properties` be split into smaller, more focused modules?**
  _Cohesion score 0.06451612903225806 - nodes in this community are weakly interconnected._