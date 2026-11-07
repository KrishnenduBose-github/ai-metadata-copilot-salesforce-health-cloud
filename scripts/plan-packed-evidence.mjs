// Executes only read-only Apex. Raw CLI logs and source bodies are never saved.
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildPackedPlan } from './lib/packed-evidence-plan.mjs';

const exec = promisify(execFile);
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const resume = process.argv[2] === '--resume' ? process.argv[3] : null;
if (resume && !/^\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}-\d{3}Z$/.test(resume)) throw new Error('Invalid planner run directory.');
const output = path.join(root, '.sf', 'packed-evidence-plan', resume || new Date().toISOString().replaceAll(/[:.]/g, '-'));
const template = await fs.readFile(path.join(root, 'scripts', 'plan-packed-evidence.apex'), 'utf8');
const shell = 'C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe';
const sf = 'C:/Program Files/sf/bin/sf.cmd';
const quote = value => `'${value.replaceAll("'", "''")}'`;
await fs.mkdir(output, { recursive: true });
if (resume && await fs.readFile(path.join(output, 'chunk-000.apex'), 'utf8') !== template) throw new Error('A different planner template cannot reuse cached measurements.');
await fs.writeFile(path.join(root, '.sf', 'packed-evidence-plan', 'latest.json'), JSON.stringify({ status: 'RUNNING', directory: output, readyForActivation: false }, null, 2));
let next = 0, stopped = false;
const reports = [];
async function chunk(offset, attempt = 0) {
    if (!Number.isInteger(offset) || offset < 0 || offset >= 512 || offset % 8) throw new Error('Invalid bounded planner offset.');
    const sourcePath = path.join(output, `chunk-${String(offset).padStart(3, '0')}.apex`);
    await fs.writeFile(sourcePath, template.replace('Integer requestedOffset=0;', `Integer requestedOffset=${offset};`));
    let response;
    try {
        const { stdout } = await exec(shell, ['-NoProfile', '-Command', `& ${quote(sf)} apex run --target-org metadata-copilot-new --file ${quote(sourcePath)} --json`],
            { cwd: root, encoding: 'utf8', maxBuffer: 32 * 1024 * 1024, timeout: 180000 });
        response = JSON.parse(stdout);
    } catch (error) {
        if (error.stdout) {
            try { response = JSON.parse(error.stdout); } catch { /* A failed transport is handled below. */ }
        }
        if (!response) throw new Error(`Planner transport failed at offset ${offset}; no raw output retained.`);
    }
    if (!response.result?.success) {
        if (response.name === 'Error' && attempt < 2) {
            await new Promise(resolve => setTimeout(resolve, (attempt + 1) * 1500));
            return chunk(offset, attempt + 1);
        }
        throw new Error(`Planner failed at offset ${offset}: ${response.name || 'APEX_FAILURE'}. No complete footprint is available.`);
    }
    const match = response.result.logs.match(/PACKED_PLAN:(\{[^\r\n]+\})/);
    if (!match) throw new Error(`Planner metrics missing at offset ${offset}.`);
    const report = JSON.parse(match[1]);
    if (report.dml !== 0 || !Array.isArray(report.metrics)) throw new Error('Planner read-only contract failed.');
    await fs.writeFile(path.join(output, `chunk-${String(offset).padStart(3, '0')}.json`), JSON.stringify(report));
    console.log(JSON.stringify({ offset, checked: report.metrics.length, callouts: report.callouts, cpu: report.cpu, dml: report.dml }));
    return report;
}
try {
    reports.push(await chunk(0));
    const offsets = Array.from({ length: Math.max(0, Math.ceil(reports[0].sourceCount / 8) - 1) }, (_, index) => (index + 1) * 8);
    const outcomes = await Promise.allSettled(Array.from({ length: 2 }, async () => {
        while (!stopped && next < offsets.length) {
            const offset = offsets[next++];
            try {
                const cache = resume ? await fs.readFile(path.join(output, `chunk-${String(offset).padStart(3, '0')}.json`), 'utf8').catch(error => {
                    if (error.code === 'ENOENT') return null;
                    throw error;
                }) : null;
                reports.push(cache ? JSON.parse(cache) : await chunk(offset));
            }
            catch (error) { stopped = true; throw error; }
        }
    }));
    const failure = outcomes.find(result => result.status === 'rejected');
    if (failure) throw failure.reason;
    const plan = buildPackedPlan(reports);
    await fs.writeFile(path.join(output, 'plan.json'), JSON.stringify(plan, null, 2));
    await fs.writeFile(path.join(root, '.sf', 'packed-evidence-plan', 'latest.json'), JSON.stringify({ status: 'COMPLETE_READ_ONLY_PLAN', directory: output, readyForActivation: false }, null, 2));
    console.log(JSON.stringify({ status: 'COMPLETE_READ_ONLY_PLAN', countedRows: plan.countedRows, admittedRows: plan.admittedRows, fitsCandidateBudget: plan.fitsCandidateBudget, readyForActivation: false }));
} catch (error) {
    await fs.writeFile(path.join(output, 'incomplete.json'), JSON.stringify({ status: 'INCOMPLETE', completedChunks: reports.length, readyForActivation: false, error: error.message }, null, 2));
    await fs.writeFile(path.join(root, '.sf', 'packed-evidence-plan', 'latest.json'), JSON.stringify({ status: 'INCOMPLETE', directory: output, readyForActivation: false }, null, 2));
    console.error(error.message); process.exitCode = 1;
}
