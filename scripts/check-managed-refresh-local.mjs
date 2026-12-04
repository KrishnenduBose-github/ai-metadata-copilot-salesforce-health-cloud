import fs from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { buildPackedPlan } from './lib/packed-evidence-plan.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const require = createRequire(import.meta.url);
const { ApexParserFactory, ApexErrorListener } = require(path.join(root, '.sf/snapshot-audit-tools/node_modules/@apexdevtools/apex-parser'));
const errors = [];
class Listener extends ApexErrorListener {
    constructor(file) { super(); this.file = file; }
    apexSyntaxError(line, column, message) { errors.push({ file: this.file, line, column, message }); }
}
let files = 0;
for (const directory of ['classes', 'triggers']) {
    const base = path.join(root, 'force-app/main/default', directory);
    for (const name of await fs.readdir(base)) {
        if (!/\.(cls|trigger)$/.test(name)) continue;
        const source = await fs.readFile(path.join(base, name), 'utf8');
        const { parser } = ApexParserFactory.createLexerAndParser(source, new Listener(name));
        if (directory === 'classes') parser.compilationUnit(); else parser.triggerUnit();
        files++;
    }
}
const fixture = JSON.parse(await fs.readFile(path.join(root, 'force-app/main/default/staticresources/ManagedRefreshPlannerFixture.resource'), 'utf8'));
assert.deepEqual(buildPackedPlan([fixture.report]), fixture.expected, 'Refresh planner fixture must match the JavaScript implementation.');
for (const [object, field] of [['Metadata_Evidence_Control__c', 'Refresh_Preparation__c'], ['Metadata_Evidence_Control__c', 'Refresh_Storage_Enabled__c'], ['Metadata_Evidence_Generation__c', 'Payload_Retired_At__c']]) {
    const xml = await fs.readFile(path.join(root, `force-app/main/default/objects/${object}/fields/${field}.field-meta.xml`), 'utf8');
    assert(xml.includes(`<fullName>${field}</fullName>`));
    if (field === 'Refresh_Storage_Enabled__c') assert(xml.includes('<defaultValue>false</defaultValue>'));
}
assert.equal(errors.length, 0, JSON.stringify(errors));
console.log(JSON.stringify({ apexFiles: files, grammarErrors: errors.length, plannerFixture: 'PASS', schema: 'PASS', salesforceCompilation: false }));
