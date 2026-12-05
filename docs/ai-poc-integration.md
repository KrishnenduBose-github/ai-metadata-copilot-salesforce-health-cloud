# AI Metadata Copilot: Grounded AI Proof of Concept

This integration adds two read-only paths to the Search, Impact, Security, and Optimize results:

- **Grounded brief**: copy a bounded Markdown brief into Claude Web or ChatGPT Web.
- **Live insight**: send bounded, server-read metadata evidence to the configured provider through the `MetadataAiProvider` Named Credential.

The live panel defaults to the Gemini OpenAI-compatible API format and `gemini-3.5-flash-lite`. The panel also accepts an Anthropic Messages API format and a provider-specific model name. Google lists a free standard tier for Gemini 3.5 Flash-Lite and documents its current pricing and data-use terms on the [Gemini pricing page](https://ai.google.dev/gemini-api/docs/pricing).

## Configure Gemini in Salesforce

Google currently lists a free standard tier for Gemini 2.5 Flash. Limits and data-use terms can change; check the current [Gemini pricing and data-use terms](https://ai.google.dev/gemini-api/docs/pricing). Google documents an OpenAI-compatible endpoint at `https://generativelanguage.googleapis.com/v1beta/openai/` and accepts a Gemini API key through that compatibility layer ([Google OpenAI compatibility](https://aistudio.google.com/docs/openai)).

1. Create an API key in [Google AI Studio](https://aistudio.google.com/apikey).
2. In Salesforce Setup, open **Named Credentials > External Credentials** and create `MetadataAiProviderExternal` with authentication protocol **Custom**.
3. Add a named principal called `GeminiKey` and an authentication parameter named `ApiKey`; enter the key as the parameter value. Do not add the key to source code, a permission set, or this repository.
4. In the external credential's **Custom Headers**, add `Authorization` with value `{!'Bearer ' & $Credential.MetadataAiProviderExternal.ApiKey}`. Keep the parameter reference in the formula; never paste the key into the header formula.
5. Open **Named Credentials** and create `MetadataAiProvider` with URL `https://generativelanguage.googleapis.com/v1beta/openai`, enable callouts, link `MetadataAiProviderExternal`, enable **Allow Formulas in HTTP Header**, and turn off **Generate Authorization Header**. The URL has no trailing slash because Apex appends `/chat/completions`.
6. Open `AI_Metadata_Copilot_Admin` in Setup and grant **External Credential Principal Access** to `MetadataAiProviderExternal - GeminiKey`. Grant the same principal to `AI_Metadata_Evidence_Viewer` only if those users should call the live provider. Salesforce requires the named principal to be mapped to a permission set ([Salesforce principal access](https://help.salesforce.com/s/articleView?id=sf.nc_enable_ext_cred_principal.htm&language=en_US&type=5)).

The UI also requires the existing `View_Metadata_Evidence` permission and effective Setup visibility. The new Apex class access in the permission sets does not grant Setup visibility or credential principal access.

## Switch Providers Without a Code Change

Keep the Named Credential name `MetadataAiProvider`. Store the new key in an External Credential parameter, update the endpoint and custom header in Setup, and select the provider format and model in the panel.

| Provider | Panel format | Named Credential URL | Credential header |
| --- | --- | --- | --- |
| Gemini OpenAI compatibility | OpenAI-compatible | `https://generativelanguage.googleapis.com/v1beta/openai` | `Authorization: Bearer <stored key>` |
| OpenAI | OpenAI-compatible | `https://api.openai.com/v1` | `Authorization: Bearer <stored key>` |
| Groq | OpenAI-compatible | `https://api.groq.com/openai/v1` | `Authorization: Bearer <stored key>` |
| Anthropic API | Anthropic Messages API | `https://api.anthropic.com` | `x-api-key: <stored key>` |

For Anthropic, select **Anthropic Messages API** and enter a model enabled for the account. The Apex request adds `anthropic-version: 2023-06-01`; configure the External Credential's custom header as `x-api-key` and keep the Named Credential's generated authorization header disabled. For OpenAI-compatible providers, select **OpenAI-compatible** and enter the provider's model identifier. Salesforce recommends keeping API keys in encrypted External Credential authentication parameters and using a custom header reference ([Salesforce API key headers](https://help.salesforce.com/s/articleView?id=sf.nc_custom_headers_and_api_keys.htm&language=en_US&type=5)).

The Claude Web and ChatGPT Web handoff buttons are separate from live API calls. They use the current browser account and do not need an API key.

## Office Laptop Demo

1. In Search, find a known field such as `Account.CustomerPriority__c` and wait for results.
2. Choose **Change Risk & Impact Review** and click **Generate Live AI Insights (Gemini)**. Confirm the answer includes a grounding summary and the advisory caveat.
3. In Impact, inspect the graph and generate a **Regression Test & Rollback Plan**. Review any provisional confidence and Unknown coverage statements.
4. In Security, run an audit for a field and choose **Security & PHI Remediation**. Confirm the response treats `FieldPermissions` findings as advisory and does not claim compliance.
5. In Optimize, run a scan and generate an executive summary. Confirm unused candidates remain `CoverageUnknown` unless complete relevant coverage is established.
6. Click **Copy Grounded Brief** and inspect the brief. It includes the evidence generation context when present, bounded metadata references, mandatory grounding rules, and no source code snippets.
7. Click **Ask Claude Web** or **Ask ChatGPT Web**, paste the copied brief in the new tab, and ask the external model to summarize the observed evidence. If browser clipboard access is blocked, copy from the read-only fallback box in Salesforce.
8. Run a new query on the same tab. The previous live answer and copy status clear when the result changes.

## Security and Evidence Boundaries

- Every live AI request calls `MetadataEvidenceAuthorization.requireMetadataAction()` before parsing input. It requires the existing evidence-viewer permission and Setup visibility; configured Evidence also requires the user's visible org Control record.
- AI insight generation performs no DML. It does not create Salesforce records, refresh metadata, change `Metadata_Evidence_Control__c`, or persist prompts or answers.
- Search and Impact grounding is read from the current verified Evidence Generation when available. When Evidence is unconfigured, legacy history can be used for Search but is explicitly labeled unverified with Unknown coverage.
- Security grounding calls the existing classification and field-permission services directly. It does not call `SecurityAuditOrchestrator.persistAudit()`.
- Optimize grounding caps and filters findings. Raw Apex bodies, Flow XML, stored payloads, continuation values, worker tokens, and record values are not included in the AI context.
- User questions are limited to 300 characters, checked by `AiGuardrailService`, and common contact or record identifier patterns are blocked. The brief controls perform the same local checks before copying or opening a web AI service.
- TextMatch and Ambiguous evidence are provisional, never confirmed structural dependencies. Coverage for dynamic Apex, unsupported metadata types, and the excluded fields `Goal.OrigGoalId__c` and `Metric.OrigMetricId__c` is Unknown.
- AI insights are advisory. They never certify impact completeness, unused metadata, compliance, or deletion safety. Empty `FieldPermissions` findings do not prove that sharing is safe.
- A live provider receives bounded Salesforce metadata names and summaries. Google currently states that data submitted through the Gemini API free tier can be used to improve its products. Review the provider's current terms and your organization's policy before enabling live calls with organization-specific metadata; never submit patient data or customer records.
- Provider error messages are sanitized. HTTP error bodies, provider credentials, and callout exception text are not returned to the UI.

## Validation

Run the local Lightning Web Component suite:

```powershell
npm run test:lwc
```

Run check-only validation against the connected `metadata-copilot-new` org with local Apex tests. This does not deploy source:

```powershell
sf project deploy start `
  --dry-run `
  --target-org metadata-copilot-new `
  --source-dir force-app/main/default/classes/MetadataAiInsightService.cls `
  --source-dir force-app/main/default/classes/MetadataAiInsightServiceTest.cls `
  --source-dir force-app/main/default/classes/AiMetadataCopilotController.cls `
  --source-dir force-app/main/default/lwc/metadataAiInsightsPanel `
  --source-dir force-app/main/default/lwc/aiMetadataCopilotWorkspace `
  --source-dir force-app/main/default/permissionsets/AI_Metadata_Evidence_Viewer.permissionset-meta.xml `
  --source-dir force-app/main/default/permissionsets/AI_Metadata_Copilot_Admin.permissionset-meta.xml `
  --test-level RunLocalTests `
  --wait 30
```

Review the job result, failed-test count, and `MetadataAiInsightService` coverage before any live deployment. This integration guide does not authorize a live deployment.
