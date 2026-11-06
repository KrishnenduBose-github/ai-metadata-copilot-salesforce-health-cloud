// Local visual harness only. Production LWC source is compiled unchanged;
// Lightning controls and Apex are simulated, never connected to Salesforce.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { rollup } from 'rollup';
import lwc from '@lwc/rollup-plugin';

const require = createRequire(import.meta.url);
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const output = path.join(root, '.sf/ui-preview');
const modules = path.join(output, 'modules');
fs.mkdirSync(modules, { recursive: true });
const controlCss = `:host{display:block;font:14px 'Segoe UI',sans-serif;color:#16324f}label,legend{display:block;font-size:13px;font-weight:600;margin:8px 0 5px}input,select,textarea{box-sizing:border-box;width:100%;min-height:38px;border:1px solid #9fb2c1;border-radius:5px;background:#fff;padding:8px;color:#16324f;font:inherit}button{font:inherit;border:1px solid #9fb2c1;border-radius:5px;background:white;padding:9px 15px;color:#174766;cursor:pointer;min-height:38px}button:disabled,input:disabled,select:disabled{opacity:.5;cursor:default}button:focus-visible,input:focus-visible,select:focus-visible,textarea:focus-visible{outline:3px solid #087e8b;outline-offset:2px}fieldset{border:0;padding:0;margin:0}.choices{display:flex;gap:6px;flex-wrap:wrap}.chosen{background:#eaf6f4;border-color:#087e8b}button[data-variant=brand]{background:#086c80;color:#fff;border-color:#086c80}`;
function component(name, body, html, props = [], css = controlCss) {
    const directory = path.join(modules, 'lightning', name);
    fs.mkdirSync(directory, { recursive: true });
    fs.writeFileSync(path.join(directory, name + '.js'), `import { LightningElement, api } from 'lwc';export default class PreviewControl extends LightningElement {${props.map(prop => '@api ' + prop + ';').join('')}${body}}`);
    fs.writeFileSync(path.join(directory, name + '.html'), '<template>' + html + '</template>');
    fs.writeFileSync(path.join(directory, name + '.css'), css);
}
component('button', '', '<button disabled={disabled} data-variant={variant}>{label}</button>', ['label', 'disabled', 'variant']);
component('buttonIcon', '', '<button aria-label={alternativeText} title={alternativeText}>&#8635;</button>', ['alternativeText', 'iconName', 'variant']);
component('icon', '', '<span class="icon" aria-hidden="true">&#9671;</span>', ['iconName', 'size', 'alternativeText'], ':host{display:inline-block}.icon{display:grid;place-items:center;width:32px;height:32px;border-radius:9px;background:#e5f4f3;color:#087e8b;font-size:24px}');
component('helptext', '', '<span title={content}>&#9432;</span>', ['content']);
component('input', `get checkedValue(){return this.type==='checkbox';}change(event){this.value=event.target.value;this.checked=event.target.checked;this.dispatchEvent(new CustomEvent('change',{detail:{value:this.value}}));}`,
    '<label>{label}<input type={type} placeholder={placeholder} value={value} checked={checked} disabled={disabled} maxlength={maxLength} onchange={change}></label>', ['label', 'type', 'placeholder', 'value', 'disabled', 'checked', 'maxLength']);
component('textarea', `change(event){this.value=event.target.value;this.dispatchEvent(new CustomEvent('change',{detail:{value:this.value}}));}`,
    '<label>{label}<textarea placeholder={placeholder} onchange={change}>{value}</textarea></label>', ['label', 'value', 'placeholder']);
component('combobox', `get choices(){return (this.options||[]).map(option=>({...option,selected:option.value===this.value}));}change(event){this.value=event.target.value;this.dispatchEvent(new CustomEvent('change',{detail:{value:this.value}}));}`,
    '<label>{label}<select disabled={disabled} onchange={change}><option value="">{placeholder}</option><template for:each={choices} for:item="choice"><option key={choice.value} value={choice.value} selected={choice.selected}>{choice.label}</option></template></select></label>', ['label', 'options', 'value', 'disabled', 'placeholder']);
component('radioGroup', `get choices(){return (this.options||[]).map(option=>({...option,style:option.value===this.value?'chosen':''}));}change(event){this.value=event.currentTarget.dataset.value;this.dispatchEvent(new CustomEvent('change',{detail:{value:this.value}}));}`,
    '<fieldset><legend>{label}</legend><div class="choices"><template for:each={choices} for:item="choice"><button class={choice.style} key={choice.value} data-value={choice.value} onclick={change}>{choice.label}</button></template></div></fieldset>', ['label', 'options', 'value', 'type']);
component('checkboxGroup', '', '<fieldset><legend>{label}</legend><template for:each={options} for:item="choice"><label key={choice.value}><input type="checkbox" value={choice.value}>{choice.label}</label></template></fieldset>', ['label', 'options', 'value']);
component('tab', '', '<slot></slot>', ['label', 'value']);
component('tabset', `tabs=[];@api value;discover(){const children=this.template.querySelector('slot').assignedElements({flatten:true});const tabs=children.map(tab=>({value:tab.value,label:tab.label}));if(JSON.stringify(tabs)!==JSON.stringify(this.tabs))this.tabs=tabs;for(const tab of children)tab.style.display=tab.value===this.activeTabValue?'block':'none';}renderedCallback(){this.discover();}get choices(){return this.tabs.map(tab=>({...tab,style:tab.value===this.activeTabValue?'chosen':''}));}change(event){this.value=event.currentTarget.dataset.value;this.dispatchEvent(new CustomEvent('active'));}`,
    '<nav class="choices" aria-label="Workspace tools"><template for:each={choices} for:item="choice"><button class={choice.style} key={choice.value} data-value={choice.value} onclick={change}>{choice.label}</button></template></nav><slot onslotchange={discover}></slot>', ['activeTabValue'], controlCss + 'nav{padding:14px 24px;border-bottom:1px solid #d9e5eb;gap:9px}nav button{border:0;background:transparent;border-radius:5px}.chosen{background:#eaf6f4!important;color:#086c80;font-weight:700}');
component('datatable', `get records(){return (this.data||[]).map((row,index)=>({id:index,cells:(this.columns||[]).map(column=>({id:column.fieldName,value:row[column.fieldName]??'Unknown'}))}));}`,
    '<table><thead><tr><template for:each={columns} for:item="column"><th key={column.fieldName}>{column.label}</th></template></tr></thead><tbody><template for:each={records} for:item="record"><tr key={record.id}><template for:each={record.cells} for:item="cell"><td key={cell.id}>{cell.value}</td></template></tr></template></tbody></table>', ['data', 'columns', 'keyField', 'hideCheckboxColumn', 'enableInfiniteLoading', 'isLoading'], controlCss + 'table{border-collapse:collapse;width:100%;font-size:13px}th{text-align:left;background:#f4f8fa}td,th{padding:13px 10px;border-bottom:1px solid #d9e5eb}');

const entry = path.join(output, 'entry.js');
fs.writeFileSync(entry, `import {createElement} from 'lwc';import Workspace from 'c/aiMetadataCopilotWorkspace';import Navigator from 'c/metadataNavigator';
window.__PREVIEW_SERVICE__=async(id,args={})=>{
 const available=window.__PREVIEW_AVAILABLE__===true;const name=id.split('.').pop();const generationId='preview-generation';
 const object={key:'object-account',kind:'Object',label:'Account',qualifiedName:'Account'};
 const field={key:'field-priority',kind:'CustomField',label:'Customer priority',qualifiedName:'Account.Priority__c',ownerName:'Account'};
 if(name==='getEvidenceStatus')return {paused:!available,status:available?'Published':'Paused',currentGenerationId:available?generationId:null,lastVerified:available?'2026-11-06T09:00:00Z':null};
 if(name==='getEvidenceHistory')return available?[]:[{runId:'preview-run',status:'Incomplete',stage:'NORMALIZE',failureCode:'EVIDENCE_FIELD_OWNER_UNRESOLVED'}];
 if(name==='checkHealth')return {isHealthy:available,lastSuccessfulRefreshStatus:available?'Published':'Unavailable',indexedItemCount:available?2:null,usageRecordCount:available?1:null,snapshotCount:null,warnings:available?[]:['A compatible published generation is not available.'],recommendations:[]};
 if(name==='getDeploymentWorkspaceState')return {snapshots:[],snapshotStorageReady:false,setupMessage:'Review snapshot eligibility and permissions before capturing a baseline.'};
 if(name==='getMetadataTargets')return available?{status:'Available',generationId,paused:false,lastVerified:'2026-11-06T09:00:00Z',message:'Showing compatible verified example metadata. Relevant relationship coverage remains unknown.',options:args.kind==='Object'?[object]:[field]}:{status:'Unavailable',paused:true,options:[],message:'Verified catalog unavailable. Review evidence diagnostics with a metadata administrator.'};
 if(['searchMetadata','searchMetadataDirectFiltered','searchSelectedMetadata','searchMetadataSelected'].includes(name)){const request=args.request||args;const row={rowKey:'preview-reference',metadataName:'AccountReviewService',sourceMetadataName:'AccountReviewService',metadataType:'ApexClass',sourceMetadataType:'ApexClass',usageType:'UsesField',metadataKey:request.queryText,targetKey:request.queryText,matchText:request.queryText,confidence:'TextMatch',context:'TextMatch: Apex.Text at body:120',contextSnippet:'TextMatch: Apex.Text at body:120'};const response={evidenceStatus:'VerifiedEvidence',evidenceGenerationId:generationId,normalizedQueryText:request.queryText,normalizedQueryType:request.queryType,queryText:request.queryText,queryType:request.queryType,summary:'One reference returned from this illustrative generation. Relevant relationship coverage remains unknown.',severity:'Unknown',impactLevel:'Unknown',matchedComponents:[row],rows:[row],matchCount:1,sourceTypeCounts:[],usageTypeCounts:[]};return ['searchMetadataSelected','searchSelectedMetadata'].includes(name)?JSON.stringify(response):response;}
 throw new Error('This local visual preview does not run Salesforce operations.');
};
document.getElementById('app').appendChild(createElement(window.__PREVIEW_BASIC__?'c-metadata-navigator':'c-ai-metadata-copilot-workspace',{is:window.__PREVIEW_BASIC__?Navigator:Workspace}));`);
const bundle = await rollup({ input: entry, plugins: [
    { name: 'preview-services', resolveId(id) {
        if (id === 'lwc') return path.join(root, 'node_modules/@lwc/engine-dom/dist/index.js');
        if (id.startsWith('c/')) return path.join(root, 'force-app/main/default/lwc', id.slice(2), id.slice(2) + '.js');
        if (id.startsWith('@salesforce/')) return '\0preview:' + id;
    }, load(id) {
        if (id.startsWith('\0preview:@salesforce/customPermission/')) return 'export default false;';
        if (id.startsWith('\0preview:')) return `export default args=>window.__PREVIEW_SERVICE__(${JSON.stringify(id.slice(9))},args);`;
    } },
    lwc({ rootDir: root, modules: [{ dir: path.join(root, 'force-app/main/default/lwc') }, { dir: modules }] })
], onwarn(warning) { if (warning.code !== 'CIRCULAR_DEPENDENCY') console.error(warning.message); } });
const generated = await bundle.generate({ format: 'iife', name: 'MetadataUiPreview' });
await bundle.close();
const html = `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Metadata Navigator - local design preview</title><style>body{margin:0;background:#edf2f6;font:14px 'Segoe UI',sans-serif}#notice{padding:12px 24px;background:#16324f;color:white;line-height:1.5}#app{max-width:1280px;margin:24px auto;padding:0 20px}@media(max-width:760px){#app{padding:0 8px;margin:12px auto}}</style><div id="notice">LOCAL DESIGN PREVIEW - simulated services and Lightning controls. No Salesforce connection or writes.</div><main id="app"></main><script>window.process={env:{NODE_ENV:"production"}};</script><script>${generated.output[0].code.replaceAll('</script', '<\\/script')}</script></html>`;
fs.writeFileSync(path.join(output, 'preview.html'), html);
if (process.argv[2]) {
    const { chromium } = require(path.resolve(process.argv[2], 'playwright'));
    const browser = await chromium.launch({ headless: true, channel: 'msedge' });
    const errors = [];
    const desktop = await browser.newPage({ viewport: { width: 1440, height: 1080 } });
    desktop.on('pageerror', error => { errors.push(error.message); console.error('Local preview:', error.message); });
    await desktop.setContent(html); await desktop.getByRole('button', { name: 'Home', exact: true }).waitFor({ timeout: 5000 });
    const artifacts = path.join(root, 'docs/evidence/ui-redesign'); fs.mkdirSync(artifacts, { recursive: true });
    await desktop.screenshot({ path: path.join(artifacts, 'home-desktop.png'), fullPage: true });
    const available = await browser.newPage({ viewport: { width: 1440, height: 1080 } });
    available.on('pageerror', error => errors.push(error.message));
    await available.setContent(html.replace('<script>', '<script>window.__PREVIEW_AVAILABLE__=true;</script><script>'));
    await available.getByRole('button', { name: /Find references/ }).focus();
    await available.keyboard.press('Enter');
    await available.getByRole('combobox', { name: 'Choose object' }).selectOption('Account');
    await available.getByRole('combobox', { name: 'Choose field' }).selectOption('Account.Priority__c');
    await available.locator('lightning-button').getByRole('button', { name: 'Search', exact: true }).click();
    await available.getByText('One reference returned', { exact: false }).waitFor();
    await available.screenshot({ path: path.join(artifacts, 'search-desktop.png'), fullPage: true });
    await available.setViewportSize({ width: 390, height: 844 });
    await available.screenshot({ path: path.join(artifacts, 'search-mobile.png'), fullPage: true });
    const overflow = await available.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
    const basic = await browser.newPage({ viewport: { width: 1440, height: 1080 } });
    basic.on('pageerror', error => errors.push(error.message));
    await basic.setContent(html.replace('<script>', '<script>window.__PREVIEW_AVAILABLE__=true;window.__PREVIEW_BASIC__=true;</script><script>'));
    await basic.getByRole('combobox', { name: 'Choose object' }).selectOption('Account');
    await basic.getByRole('combobox', { name: 'Choose field' }).selectOption('Account.Priority__c');
    await basic.getByRole('button', { name: 'Run Search', exact: true }).click();
    await basic.getByRole('heading', { name: 'References returned' }).waitFor();
    await basic.screenshot({ path: path.join(artifacts, 'navigator-desktop.png'), fullPage: true });
    fs.writeFileSync(path.join(artifacts, 'local-browser-check.json'), JSON.stringify({ simulatedServices: true, simulatedLightningControls: true, actualLwcSource: true, errors, mobileHorizontalOverflow: overflow, homeKeyboardActivation: 'PASS local fixture', selectorToSearchBothInterfaces: 'PASS local fixture', salesforceBrowserValidation: 'OPEN', screenReaderValidation: 'OPEN' }, null, 2));
    await browser.close();
    if (errors.length || overflow) throw new Error('Local preview browser checks failed: ' + JSON.stringify({ errors, overflow }));
    console.log('Local source preview rendered; desktop/mobile artifacts saved. Salesforce browser validation remains OPEN.');
} else console.log(path.join(output, 'preview.html'));
