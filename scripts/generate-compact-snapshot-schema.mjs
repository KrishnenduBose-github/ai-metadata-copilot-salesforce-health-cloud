// Generates only the approved additive local metadata. Never deploys or writes org data.
import fs from 'node:fs/promises';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const schema = JSON.parse(await fs.readFile(path.join(root, 'docs/proposals/compact-snapshot-v1/schema.json'), 'utf8'));
const objects = path.join(root, 'force-app/main/default/objects');
const escape = value => String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const label = name => name.replace(/__c$/, '').replaceAll('_', ' ');
const xml = (type, lines) => `<?xml version="1.0" encoding="UTF-8"?>\n<${type} xmlns="http://soap.sforce.com/2006/04/metadata">\n${lines.join('\n')}\n</${type}>\n`;
async function writeFields(object, fields) {
  const dir = path.join(objects, object, 'fields'); await fs.mkdir(dir, { recursive: true });
  for (const [name, notation] of Object.entries(fields)) {
    let type = notation.replace('!', '');
    const lines = [`    <fullName>${name}</fullName>`];
    const required = notation.endsWith('!') || ['Key', 'OrgKey'].includes(type);
    if (type.startsWith('Lookup(')) {
      lines.push('    <deleteConstraint>Restrict</deleteConstraint>');
    } else if (type === 'Key' || type === 'OrgKey') {
      lines.push(`    <caseSensitive>${type === 'Key'}</caseSensitive>`, '    <externalId>true</externalId>');
    }
    lines.push(`    <label>${escape(label(name))}</label>`);
    if (type === 'Key' || type === 'OrgKey' || type === 'Digest' || type.startsWith('Text(')) {
      const length = type === 'Key' || type === 'Digest' ? 64 : type === 'OrgKey' ? 18 : Number(type.match(/\d+/)[0]);
      lines.push(`    <length>${length}</length>`, `    <required>${required}</required>`, '    <type>Text</type>');
      if (['Key', 'OrgKey'].includes(type)) lines.push('    <unique>true</unique>');
    } else if (type.startsWith('Lookup(')) {
      const target = type.slice(7, -1);
      lines.push(`    <referenceTo>${target}</referenceTo>`, `    <relationshipLabel>${escape(label(object))} ${escape(label(name))}</relationshipLabel>`,
        `    <relationshipName>Snap_${createHash('sha256').update(object+name).digest('hex').slice(0,24)}</relationshipName>`, '    <type>Lookup</type>');
    } else if (type === 'Number') {
      lines.push('    <precision>18</precision>', '    <scale>0</scale>', '    <type>Number</type>');
    } else if (type === 'DateTime') lines.push('    <type>DateTime</type>');
    else if (type.startsWith('Checkbox(')) {
      lines.push(`    <defaultValue>${type.includes('true')}</defaultValue>`, '    <type>Checkbox</type>');
    } else if (type.startsWith('LongTextArea(')) {
      lines.push(`    <length>${type.match(/\d+/)[0]}</length>`, '    <type>LongTextArea</type>', '    <visibleLines>3</visibleLines>');
    } else if (type.startsWith('RestrictedPicklist(')) {
      lines.push(`    <required>${required}</required>`, '    <type>Picklist</type>', '    <valueSet>', '        <restricted>true</restricted>', '        <valueSetDefinition>', '            <sorted>false</sorted>');
      for (const value of type.slice(19, -1).split(',')) lines.push(`            <value><fullName>${value}</fullName><default>false</default><label>${value}</label></value>`);
      lines.push('        </valueSetDefinition>', '    </valueSet>');
    } else throw new Error(`Unsupported type: ${notation}`);
    await fs.writeFile(path.join(dir, `${name}.field-meta.xml`), xml('CustomField', lines));
  }
}
for (const [object, config] of Object.entries(schema.newObjects)) {
  const lines = Object.entries(schema.newObjectDefaults).map(([key, value]) => `    <${key}>${value}</${key}>`);
  const objectLabel = label(object);
  lines.push(`    <label>${objectLabel}</label>`, `    <nameField><displayFormat>${config.name.replace('AutoNumber ', '')}</displayFormat><label>${objectLabel} Number</label><type>AutoNumber</type></nameField>`,
    `    <pluralLabel>${objectLabel}s</pluralLabel>`, '    <sharingModel>Private</sharingModel>');
  const dir = path.join(objects, object); await fs.mkdir(dir, { recursive: true });
  await fs.writeFile(path.join(dir, `${object}.object-meta.xml`), xml('CustomObject', lines));
  await writeFields(object, config.fields);
}
for (const [object, fields] of Object.entries(schema.existingObjectAdditions)) await writeFields(object, fields);
console.log('Generated 3 additive objects and 79 fields locally; no deployment.');
