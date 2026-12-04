// Local grammar/schema checks only. This is not Salesforce compilation or runtime evidence.
import fs from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const require=createRequire(import.meta.url);
const { ApexParserFactory,ApexErrorListener }=require(path.join(root,'.sf/snapshot-audit-tools/node_modules/@apexdevtools/apex-parser'));
const errors=[], sourceDigests={};
class Listener extends ApexErrorListener {
    constructor(file) { super(); this.file=file; }
    apexSyntaxError(line,column,message) { errors.push({file:this.file,line,column,message}); }
}
for(const directory of ['classes','triggers']) {
    const base=path.join(root,'force-app/main/default',directory);
    for(const name of (await fs.readdir(base)).sort()) {
        if(!/\.(cls|trigger)$/.test(name)) continue;
        const file=`force-app/main/default/${directory}/${name}`;
        const source=await fs.readFile(path.join(root,file),'utf8');
        await fs.access(path.join(root,file+'-meta.xml'));
        const { parser }=ApexParserFactory.createLexerAndParser(source,new Listener(file));
        if(directory==='classes') parser.compilationUnit(); else parser.triggerUnit();
        sourceDigests[file]=createHash('sha256').update(source).digest('hex');
    }
}
const dir=path.join(root,'docs/proposals/compact-snapshot-v1');
const schema=JSON.parse(await fs.readFile(path.join(dir,'schema.json'),'utf8'));
const groups={...Object.fromEntries(Object.entries(schema.newObjects).map(([name,config])=>[name,config.fields])),...schema.existingObjectAdditions};
let fields=0; const relationships=new Set();
for(const [object,definitions] of Object.entries(groups)) {
    for(const field of Object.keys(definitions)) {
        const xml=await fs.readFile(path.join(root,`force-app/main/default/objects/${object}/fields/${field}.field-meta.xml`),'utf8');
        assert(xml.includes(`<fullName>${field}</fullName>`)); fields++;
        const relationship=xml.match(/<relationshipName>([^<]+)</);
        if(relationship) { assert(relationship[1].length<=40); assert(!relationships.has(relationship[1])); relationships.add(relationship[1]); assert(xml.includes('<deleteConstraint>Restrict</deleteConstraint>')); }
    }
}
assert.equal(fields,80);
const permissions=await fs.readFile(path.join(root,'force-app/main/default/permissionsets/AI_Metadata_Snapshot_Viewer.permissionset-meta.xml'),'utf8');
assert(!permissions.includes('Payload__c')&&!permissions.includes('Continuation__c'));
const report=JSON.parse(await fs.readFile(path.join(dir,'local-validation.json'),'utf8'));
report.checks.apexGrammar={status:errors.length?'FAIL':'PASS',files:Object.keys(sourceDigests).length,
    parser:'@apexdevtools/apex-parser 5.3.0',errors,salesforceCompilation:false,typeChecking:false,
    checkedAtUTC:new Date().toISOString(),sourceDigest:createHash('sha256').update(JSON.stringify(sourceDigests)).digest('hex'),sourceDigests};
report.checks.schemaParity={status:'PASS',objects:3,fields,restrictiveLookupNames:relationships.size,rawViewerPayloadGrant:false};
await fs.writeFile(path.join(dir,'local-validation.json'),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify({apexFiles:Object.keys(sourceDigests).length,syntaxErrors:errors.length,fields,restrictiveLookups:relationships.size,salesforceValidation:'NOT_PERFORMED_BY_THIS_LOCAL_CHECK'},null,2));
if(errors.length) { console.error(JSON.stringify(errors)); process.exitCode=1; }
