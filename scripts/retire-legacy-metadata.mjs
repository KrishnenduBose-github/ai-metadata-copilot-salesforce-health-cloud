// Exports contain org data. Only ignored local archives retain raw payloads.
import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import { inspectArchive, retirementOrder, sha256, parseArchiveResponse } from './lib/legacy-archive.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const exec = promisify(execFile);
const [command, ...args] = process.argv.slice(2);
const option = name => args[args.indexOf(name) + 1];
const target = args.includes('--target-org') ? option('--target-org') : '';
const orgId = args.includes('--expected-org') ? option('--expected-org') : '';
if (!['export', 'inspect', 'retire'].includes(command) || !/^[a-zA-Z0-9._@-]+$/.test(target) || !/^[a-zA-Z0-9]{18}$/.test(orgId)) {
    throw new Error('Usage: node scripts/retire-legacy-metadata.mjs export|inspect|retire --target-org ALIAS --expected-org ORG_ID [--archive PATH --archive-sha256 DIGEST]');
}
const outputDirectory = path.join(root, '.metadata-archives');
await fs.mkdir(outputDirectory, { recursive: true });
const directory = await fs.mkdtemp(path.join(os.tmpdir(), 'metadata-retirement-'));
let executor;
if (process.env.SF_SDK_ENTRYPOINT) {
    const sdk = createRequire(path.resolve(process.env.SF_SDK_ENTRYPOINT));
    const { Org } = sdk('@salesforce/core');
    const { ExecuteService } = sdk('@salesforce/apex-node');
    const org = await Org.create({ aliasOrUsername: target });
    if (![orgId, orgId.slice(0, 15)].includes(org.getOrgId())) throw new Error('Archive SDK target org mismatch.');
    executor = new ExecuteService(org.getConnection());
}
let sequence = 0;
const quote = value => `'${value.replaceAll("'", "''")}'`;
const encode = value => `EncodingUtil.base64Decode('${Buffer.from(JSON.stringify(value)).toString('base64')}').toString()`;
async function apex(expression, checks = '') {
    const file = path.join(directory, `${sequence++}.apex`);
    const source = `System.assertEquals('${orgId}',String.valueOf(UserInfo.getOrganizationId()),'ARCHIVE_TARGET_MISMATCH');\n${checks}\nObject wire=JSON.deserializeUntyped(JSON.serialize(${expression})); if(wire instanceof Map<String,Object>) { Map<String,Object> page=(Map<String,Object>)wire; if(page.containsKey('payload')) { page.put('payloadBase64',EncodingUtil.base64Encode(Blob.valueOf((String)page.remove('payload')))); } } System.debug(LoggingLevel.ERROR,'ARCHIVE_RESULT:'+JSON.serialize(wire));\n`;
    await fs.writeFile(file, source, { flag: 'wx' });
    if (executor) {
        let response;
        try { response = await executor.executeAnonymous({ apexCode: source }); }
        catch { throw new Error('Salesforce transport failed. Inspect the recorded batch outcome before retrying a deletion.'); }
        return parseArchiveResponse({ result: { success: response.success, logs: response.logs,
            exceptionMessage: response.diagnostic?.[0]?.exceptionMessage || response.diagnostic?.[0]?.compileProblem } });
    }
    const cliArgs = ['apex', 'run', '--target-org', target, '--file', file, '--json'];
    let stdout;
    try {
        const result = process.platform === 'win32'
            ? await exec('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', `[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); $OutputEncoding = [Console]::OutputEncoding; & sf ${cliArgs.map(quote).join(' ')}`], { cwd: root, env: { ...process.env, SF_DISABLE_TELEMETRY: 'true', SF_AUTOUPDATE_DISABLE: 'true' }, timeout: 180000, maxBuffer: 32 * 1024 * 1024 })
            : await exec('sf', cliArgs, { cwd: root, env: { ...process.env, SF_DISABLE_TELEMETRY: 'true', SF_AUTOUPDATE_DISABLE: 'true' }, timeout: 180000, maxBuffer: 32 * 1024 * 1024 });
        stdout = result.stdout;
    } catch (error) {
        // CLI failures can contain sensitive debug logs; report only the Apex reason.
        if (!error.stdout) throw new Error('Salesforce transport failed. Do not retry a deletion until its outcome has been reviewed.');
        stdout = error.stdout;
    }
    const response = JSON.parse(stdout);
    return parseArchiveResponse(response);
}
try {
    if (command === 'export') {
        const archive = { format: 'metadata-legacy-archive-v1', orgId, exportedAt: new Date().toISOString(), counts: Object.fromEntries(retirementOrder.map(name => [name, 0])), pages: [] };
        for (const name of retirementOrder) {
            let after = null;
            for (;;) {
                const page = await apex(`MetadataLegacyRetirement.preview('${name}',${after ? `'${after}'` : 'null'})`);
                if (!page.count) break;
                if (sha256(page.payload) !== page.digest) throw new Error('Export checksum mismatch; nothing can be retired.');
                archive.pages.push({ payload: page.payload, digest: page.digest });
                archive.counts[name] += page.count; after = page.afterId;
                if (archive.pages.length > 400) throw new Error('Export exceeds the 10,000-record review bound.');
            }
            console.log(JSON.stringify({ phase: 'EXPORT_VERIFIED', object: name, records: archive.counts[name] }));
        }
        inspectArchive(archive, orgId);
        const file = path.join(outputDirectory, `${new Date().toISOString().replaceAll(/[:.]/g, '-')}.json`);
        const contents = JSON.stringify(archive, null, 2) + '\n';
        await fs.writeFile(file, contents, { flag: 'wx' });
        const persisted = await fs.readFile(file, 'utf8'); inspectArchive(JSON.parse(persisted), orgId);
        console.log(JSON.stringify({ archive: file, sha256: sha256(persisted), counts: archive.counts, status: 'EXPORTED_NOT_DELETED' }));
    } else {
        if (!args.includes('--archive')) throw new Error('An archive path is required.');
        const file = path.resolve(option('--archive'));
        const contents = await fs.readFile(file, 'utf8'); const archive = JSON.parse(contents);
        const inspected = inspectArchive(archive, orgId);
        if (command === 'inspect') console.log(JSON.stringify({ ...inspected, sha256: sha256(contents), status: 'ARCHIVE_VERIFIED' }));
        else {
            if (!args.includes('--archive-sha256') || option('--archive-sha256') !== sha256(contents)) throw new Error('Retirement requires the exact reviewed archive SHA-256.');
            // Every exported page is rechecked before the first delete, then again under lock per batch.
            for (let offset = 0; offset < archive.pages.length; offset += 3) {
                const pages = archive.pages.slice(offset, offset + 3);
                const checks = pages.map(page => {
                    const value = JSON.parse(page.payload), ids = value.records.map(record => record.Id);
                    return `System.assertEquals('${page.digest}',MetadataLegacyRetirement.review('${value.object}',(List<Id>)JSON.deserialize(${encode(ids)},List<Id>.class)).digest,'RETIREMENT_REVIEW_CHANGED');`;
                }).join('\n');
                await apex(String(pages.length), checks + '\nSystem.assertEquals(0,Limits.getDmlStatements());');
            }
            // Re-enumeration detects added records and missing pages, not only changes to archived IDs.
            for (const name of retirementOrder) {
                const exported = archive.pages.filter(page => JSON.parse(page.payload).object === name);
                const checks = exported.map((page, index) => {
                    const previous = index ? JSON.parse(exported[index - 1].payload).records.at(-1).Id : null;
                    return `System.assertEquals('${page.digest}',MetadataLegacyRetirement.preview('${name}',${previous ? `'${previous}'` : 'null'}).digest,'RETIREMENT_INVENTORY_CHANGED');`;
                });
                const tail = exported.length ? JSON.parse(exported.at(-1).payload).records.at(-1).Id : null;
                checks.push(`System.assertEquals(0,MetadataLegacyRetirement.preview('${name}',${tail ? `'${tail}'` : 'null'}).count,'RETIREMENT_INVENTORY_CHANGED');`);
                for (let offset = 0; offset < checks.length; offset += 3) {
                    await apex('true', checks.slice(offset, offset + 3).join('\n') + '\nSystem.assertEquals(0,Limits.getDmlStatements());');
                }
            }
            const receiptFile = path.join(outputDirectory, `${path.basename(file)}.retirement-${Date.now()}.jsonl`);
            console.log(JSON.stringify({ phase: 'REVIEW_MATCHED', counts: archive.counts, archiveSha256: sha256(contents) }));
            await fs.writeFile(receiptFile, JSON.stringify({ orgId, archiveSha256: sha256(contents), status: 'STARTED' }) + '\n', { flag: 'wx' });
            for (const name of retirementOrder) for (const page of archive.pages.filter(entry => JSON.parse(entry.payload).object === name)) {
                const value = JSON.parse(page.payload), ids = value.records.map(record => record.Id);
                await fs.appendFile(receiptFile, JSON.stringify({ status: 'SUBMITTING', object: name, ids, digest: page.digest }) + '\n');
                const deleted = await apex(`MetadataLegacyRetirement.removeReviewedBatch('${name}',(List<Id>)JSON.deserialize(${encode(ids)},List<Id>.class),'${page.digest}')`);
                await fs.appendFile(receiptFile, JSON.stringify({ status: 'DELETED', object: name, ids, digest: page.digest, deleted }) + '\n');
            }
            console.log(JSON.stringify({ status: 'RETIRED', counts: archive.counts, receipts: receiptFile, accountingReconciliationRequired: true }));
        }
    }
} finally {
    // The only temporary files are our anonymous Apex requests; archives remain intact.
    const resolved = path.resolve(directory), temporaryRoot = path.resolve(os.tmpdir()) + path.sep;
    if (!resolved.startsWith(temporaryRoot) || !path.basename(resolved).startsWith('metadata-retirement-')) throw new Error('Temporary cleanup target is outside the intended directory.');
    await fs.rm(resolved, { recursive: true });
}
