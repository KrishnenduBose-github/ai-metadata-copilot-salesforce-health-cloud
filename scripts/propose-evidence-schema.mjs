// Produces review-only Metadata API XML outside every Salesforce package directory.
import fs from 'node:fs';
import path from 'node:path';

const destination = 'docs/proposals/evidence-schema-v1';
const definitions = [];
const text = (name, length = 255, flags = '') => ({ name, type: 'Text', length, flags });
const number = (name) => ({ name, type: 'Number', precision: 18, scale: 0 });
const date = (name) => ({ name, type: 'DateTime' });
const longText = (name, length = 65536) => ({ name, type: 'LongTextArea', length });
const lookup = (name, reference, relationship) => ({ name, type: 'Lookup', reference, relationship });
const picklist = (name, values) => ({ name, type: 'Picklist', values });
const checkbox = (name, defaultValue) => ({ name, type: 'Checkbox', defaultValue });
const add = (name, label, prefix, fields, parent = false) => definitions.push({ name, label, prefix, fields, parent });

add('Metadata_Evidence_Control__c', 'Metadata Evidence Control', 'MEC', [
  text('Org_Id__c', 18, 'unique'), text('Scope_Version__c', 80),
  lookup('Current_Generation__c', 'Metadata_Evidence_Generation__c', 'Current_Evidence_Controls'),
  lookup('Previous_Generation__c', 'Metadata_Evidence_Generation__c', 'Previous_Evidence_Controls'),
  lookup('Active_Run__c', 'Metadata_Evidence_Run__c', 'Active_Evidence_Controls'),
  number('Fence__c'), checkbox('Enabled__c', false), checkbox('Paused__c', true),
  number('Reserved_KB__c'), number('Storage_Reserve_KB__c'),
  number('Heartbeat_Timeout_Seconds__c'), number('Queue_Timeout_Seconds__c'),
  text('Policy_Version__c', 80), longText('Policy__c', 8192),
]);
add('Metadata_Evidence_Run__c', 'Metadata Evidence Run', 'MER', [
  text('Run_Key__c', 64, 'unique'), text('Org_Id__c', 18, 'index'),
  lookup('Control__c', 'Metadata_Evidence_Control__c', 'Evidence_Runs'),
  lookup('Generation__c', 'Metadata_Evidence_Generation__c', 'Originating_Evidence_Runs'),
  picklist('Status__c', ['Queued', 'Collecting', 'Normalizing', 'Persisting', 'Verifying', 'Published', 'Incomplete']),
  text('Stage__c', 80), number('Fence__c'), text('Worker_Token__c', 64),
  text('Requested_By__c', 18), text('Retrieval_Principal__c', 255), text('Job_Id__c', 18),
  text('Failure_Code__c', 80), text('Correlation_Id__c', 64),
  date('Started_At__c'), date('Heartbeat_At__c'), date('Finished_At__c'),
  longText('Counters__c', 32768), longText('Continuation__c', 32768), longText('Diagnostics__c', 32768),
]);
add('Metadata_Evidence_Generation__c', 'Metadata Evidence Generation', 'MEG', [
  text('Generation_Key__c', 64, 'unique'), text('Org_Id__c', 18, 'index'),
  lookup('Run__c', 'Metadata_Evidence_Run__c', 'Evidence_Generations'),
  picklist('Status__c', ['Staging', 'Verified', 'Published', 'Incomplete']),
  text('Schema_Version__c', 80), text('Rule_Version__c', 80),
  text('Manifest_Digest__c', 64), longText('Declared_Scope__c', 8192),
  number('Item_Count__c'), number('Relationship_Count__c'), number('Observation_Count__c'),
  number('Ambiguity_Count__c'), number('Part_Count__c'),
  date('Capture_Started_At__c'), date('Capture_Finished_At__c'),
  date('Verified_At__c'), date('Published_At__c'),
]);
add('Metadata_Evidence_Part__c', 'Metadata Evidence Part', 'MEP', [
  text('Part_Key__c', 64, 'unique'), text('Org_Id__c', 18, 'index'),
  { name: 'Generation__c', type: 'MasterDetail', reference: 'Metadata_Evidence_Generation__c', relationship: 'Evidence_Parts' },
  picklist('Part_Kind__c', ['Item', 'ObjectCatalog', 'EvidenceOverflow', 'IncomingIndex', 'NameIndex', 'Coverage', 'Manifest', 'Work']),
  text('Source_Key__c', 64, 'index'), text('Bucket__c', 2), number('Sequence__c'),
  text('Metadata_Kind__c', 80), text('Namespace__c', 80),
  text('Qualified_Name__c', 255), text('Captured_Label__c', 255),
  longText('Canonical_Identity__c', 8192), number('Entry_Count__c'),
  text('Payload_Digest__c', 64), longText('Payload__c'),
], true);
add('Metadata_Evidence_Reference__c', 'Metadata Evidence Reference', 'MEF', [
  text('Reference_Key__c', 64, 'unique'), text('Org_Id__c', 18, 'index'),
  lookup('Generation__c', 'Metadata_Evidence_Generation__c', 'Saved_Evidence_References'),
  text('Parent_Record_Id__c', 18, 'index'),
  picklist('Parent_Kind__c', ['ImpactAssessment', 'OptimizationFinding', 'Documentation']),
  date('Recorded_At__c'),
]);

const escape = (value) => String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const tag = (name, value) => `<${name}>${escape(value)}</${name}>`;
const label = (name) => name.replace(/__c$/, '').replaceAll('_', ' ');
for (const definition of definitions) {
  for (const field of definition.fields) {
    field.required = field.type === 'MasterDetail' || field.flags === 'unique' || field.name === 'Org_Id__c'
      || ['Status__c', 'Part_Kind__c', 'Parent_Kind__c', 'Parent_Record_Id__c'].includes(field.name)
      || (field.name === 'Generation__c' && definition.name === 'Metadata_Evidence_Reference__c')
      || (field.name === 'Run__c' && definition.name === 'Metadata_Evidence_Generation__c')
      || (field.name === 'Control__c' && definition.name === 'Metadata_Evidence_Run__c');
  }
}
function fieldXml(field) {
  const parts = [tag('fullName', field.name)];
  if (field.flags) parts.push(tag('caseSensitive', false));
  if (field.type === 'Checkbox') parts.push(tag('defaultValue', field.defaultValue));
  if (field.type === 'Lookup') parts.push(tag('deleteConstraint', 'Restrict'));
  if (field.flags) parts.push(tag('externalId', true));
  parts.push(tag('label', label(field.name)));
  if (field.length) parts.push(tag('length', field.length));
  if (field.precision) parts.push(tag('precision', field.precision));
  if (field.reference) {
    parts.push(tag('referenceTo', field.reference), tag('relationshipLabel', label(field.relationship)), tag('relationshipName', field.relationship));
  }
  if (field.type === 'MasterDetail') parts.push(tag('reparentableMasterDetail', false));
  if (field.required && field.type !== 'MasterDetail') parts.push(tag('required', true));
  if (field.scale !== undefined) parts.push(tag('scale', field.scale));
  parts.push(tag('type', field.type));
  if (field.flags) parts.push(tag('unique', field.flags === 'unique'));
  if (field.values) parts.push(`<valueSet><restricted>true</restricted><valueSetDefinition><sorted>false</sorted>${field.values.map((value) => `<value>${tag('fullName', value)}<default>false</default>${tag('label', value)}</value>`).join('')}</valueSetDefinition></valueSet>`);
  if (field.type === 'LongTextArea') parts.push(tag('visibleLines', 3));
  return `<fields>${parts.join('')}</fields>`;
}

fs.mkdirSync(path.join(destination, 'objects'), { recursive: true });
for (const definition of definitions) {
  const sharing = definition.parent ? 'ControlledByParent' : 'Private';
  const xml = `<?xml version="1.0" encoding="UTF-8"?>\n<CustomObject xmlns="http://soap.sforce.com/2006/04/metadata">\n`
    + '<deploymentStatus>InDevelopment</deploymentStatus>\n'
    + tag('externalSharingModel', sharing) + '\n'
    + definition.fields.map(fieldXml).join('\n') + '\n'
    + tag('label', definition.label) + '\n'
    + `<nameField><displayFormat>${definition.prefix}-{00000000}</displayFormat><label>${definition.label} Number</label><type>AutoNumber</type></nameField>\n`
    + tag('pluralLabel', `${definition.label}s`) + '\n'
    + tag('sharingModel', sharing) + '\n</CustomObject>\n';
  fs.writeFileSync(path.join(destination, 'objects', `${definition.name}.object`), xml);
}
const customPermissions = [
  { name: 'View_Metadata_Evidence', label: 'View Metadata Evidence' },
  { name: 'Metadata_Copilot_Administrator', label: 'Metadata Copilot Administrator' },
];
fs.mkdirSync(path.join(destination, 'customPermissions'), { recursive: true });
for (const permission of customPermissions) {
  fs.writeFileSync(path.join(destination, 'customPermissions', `${permission.name}.customPermission`), `<?xml version="1.0" encoding="UTF-8"?>\n<CustomPermission xmlns="http://soap.sforce.com/2006/04/metadata">${tag('description', 'Proposed G1 intent right. Does not grant Setup visibility or activate capture.')}<isLicensed>false</isLicensed>${tag('label', permission.label)}</CustomPermission>\n`);
}
const viewerFields = {
  Metadata_Evidence_Control__c: ['Scope_Version__c', 'Current_Generation__c', 'Previous_Generation__c', 'Active_Run__c', 'Enabled__c', 'Paused__c', 'Policy_Version__c'],
  Metadata_Evidence_Run__c: ['Generation__c', 'Stage__c', 'Failure_Code__c', 'Correlation_Id__c', 'Started_At__c', 'Heartbeat_At__c', 'Finished_At__c'],
  Metadata_Evidence_Generation__c: ['Schema_Version__c', 'Rule_Version__c', 'Manifest_Digest__c', 'Capture_Started_At__c', 'Capture_Finished_At__c', 'Verified_At__c', 'Published_At__c'],
  Metadata_Evidence_Part__c: [],
  Metadata_Evidence_Reference__c: [],
};
const permissionSets = [
  { name: 'AI_Metadata_Evidence_Viewer', label: 'AI Metadata Evidence Viewer', admin: false },
  { name: 'AI_Metadata_Copilot_Admin', label: 'AI Metadata Copilot Admin', admin: true },
];
fs.mkdirSync(path.join(destination, 'permissionsets'), { recursive: true });
for (const role of permissionSets) {
  const elements = ['<classAccesses><apexClass>AiMetadataCopilotController</apexClass><enabled>true</enabled></classAccesses>', '<classAccesses><apexClass>MetadataNavigatorController</apexClass><enabled>true</enabled></classAccesses>'];
  for (const permission of customPermissions) {
    if (role.admin || permission.name === 'View_Metadata_Evidence') elements.push(`<customPermissions><enabled>true</enabled>${tag('name', permission.name)}</customPermissions>`);
  }
  elements.push(tag('description', 'G1 proposal only. Requires existing Setup visibility, explicit Org sharing and approved Apex enforcement; does not grant Setup, Author Apex or activation.'));
  for (const definition of definitions) {
    for (const field of definition.fields) {
      // Platform-required fields cannot be configured through field permissions.
      const readable = role.admin ? !['Worker_Token__c', 'Continuation__c'].includes(field.name) : viewerFields[definition.name].includes(field.name);
      if (!field.required && readable) elements.push(`<fieldPermissions>${tag('editable', role.admin)}${tag('field', `${definition.name}.${field.name}`)}<readable>true</readable></fieldPermissions>`);
    }
  }
  elements.push('<hasActivationRequired>false</hasActivationRequired>', tag('label', role.label));
  for (const definition of definitions) {
    if (!role.admin && definition.name === 'Metadata_Evidence_Reference__c') continue;
    elements.push(`<objectPermissions>${tag('allowCreate', role.admin)}<allowDelete>false</allowDelete>${tag('allowEdit', role.admin)}<allowRead>true</allowRead><modifyAllRecords>false</modifyAllRecords>${tag('object', definition.name)}<viewAllRecords>false</viewAllRecords></objectPermissions>`);
  }
  fs.writeFileSync(path.join(destination, 'permissionsets', `${role.name}.permissionset`), `<?xml version="1.0" encoding="UTF-8"?>\n<PermissionSet xmlns="http://soap.sforce.com/2006/04/metadata">${elements.join('\n')}</PermissionSet>\n`);
}
fs.writeFileSync(path.join(destination, 'package.xml'), `<?xml version="1.0" encoding="UTF-8"?>\n<Package xmlns="http://soap.sforce.com/2006/04/metadata"><types>${definitions.map((definition) => tag('members', definition.name)).join('')}<name>CustomObject</name></types><types>${customPermissions.map((permission) => tag('members', permission.name)).join('')}<name>CustomPermission</name></types><types>${permissionSets.map((role) => tag('members', role.name)).join('')}<name>PermissionSet</name></types><version>66.0</version></Package>\n`);
fs.writeFileSync(path.join(destination, 'schema.json'), JSON.stringify({
  status: 'PROPOSED FOR G1 REVIEW ONLY; NOT APPROVED, NOT DEPLOYED',
  selectedDirection: 'Compact source-scoped storage selected by user in chat',
  namingAndPhysicalSchemaRequireExplicitApproval: true,
  viewerEligibility: 'Existing effective Setup visibility plus viewer intent right and authorized Org sharing; no Setup grant included',
  customPermissions,
  permissionSets,
  viewerReadableOptionalFields: viewerFields,
  objects: definitions,
}, null, 2) + '\n');
console.log(JSON.stringify({ destination, objects: definitions.length, fields: definitions.reduce((sum, definition) => sum + definition.fields.length, 0), customPermissions: customPermissions.length, permissionSets: permissionSets.length, deploymentPerformed: false }));
