import fs from 'node:fs/promises';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';

const packageDir = 'C:/Program Files/WindowsApps/OpenAI.CodexPrimaryRuntime.v26-1209-1414-0_26.1209.1414.0_x64__3k8sg7r9htsxt/dependencies/node/node_modules';
const requireFromBundle = createRequire(`${packageDir}/index.js`);
const artifactPath = requireFromBundle.resolve('@oai/artifact-tool');
const { FileBlob, SpreadsheetFile } = await import(pathToFileURL(artifactPath).href);

const outputDir = 'C:/Users/WINDOWS11/Documents/GitHub/Inventory_Plus_Capstone_v3/outputs/01a2549b-b03a-7ca3-90b7-106c0e3afbf1';
const savedPath = `${outputDir}/Inventory-Plus-Vulnerability-Risk-Tracker.xlsx`;
const notesPath = `${outputDir}/Inventory-Plus-Vulnerability-Risk-Tracker-Updated.xlsx`;
const inputPath = process.argv[2] === 'notes'
  ? savedPath
  : 'C:/Users/WINDOWS11/Downloads/Nexora-Co-Vulnerability-Risk-Analaysis-Tracker-1.xlsx';
const workbook = await SpreadsheetFile.importXlsx(await FileBlob.load(inputPath));
const sheet = workbook.worksheets.getItemAt(0);

if (process.argv[2] === 'notes') {
  sheet.getRange('I21:I23').values = [
    ['ZAP identified a JavaScript app. Closed because this is a scan classification, not a vulnerability. Use Client Spider for dynamic routes.'],
    ['ZAP asks if cached data is safe. Closed for public app files: Vercel requires revalidation. Reopen if a flagged URL serves private data.'],
    ['ZAP saw a cached response. Closed as informational because no private content was shown. Reopen if that response contains user data.'],
  ];
  workbook.recalculate();
  const check = await workbook.inspect({ kind: 'region', sheetId: sheet.name, range: 'G21:I23', maxChars: 3000 });
  console.log(check.ndjson);
  const image = await workbook.render({ sheetName: sheet.name, range: 'A21:I23', scale: 1.3, format: 'png' });
  await fs.writeFile(`${outputDir}/notes-preview.png`, new Uint8Array(await image.arrayBuffer()));
  const output = await SpreadsheetFile.exportXlsx(workbook);
  await output.save(notesPath);
  process.exit(0);
}

if (process.argv[2] === 'preview') {
  const check = await workbook.inspect({ kind: 'region', sheetId: sheet.name, range: 'A1:I13', maxChars: 3000 });
  console.log(check.ndjson);
  const image = await workbook.render({ sheetName: sheet.name, range: 'A1:I18', scale: 1.2, format: 'png' });
  await fs.writeFile(`${outputDir}/before.png`, new Uint8Array(await image.arrayBuffer()));
  process.exit(0);
}

sheet.getRange('A1').values = [['INVENTORY PLUS']];
sheet.getRange('B4').values = [['Inventory Plus Capstone Project']];
sheet.getRange('B5').values = [['Inventory Plus development team']];
sheet.getRange('B6:B7').clear({ applyTo: 'contents' });
sheet.getRange('A10:I41').clear({ applyTo: 'contents' });

const reviewed = new Date('2026-12-11T00:00:00.000Z');
const rows = [
  ['The initial ZAP scan found responses without a Content-Security-Policy header.', 'Content Security Policy (CSP) Header Not Set', 'Set the CSP header on Vercel responses, including static routes.', 'Medium', 'Development team', 'Closed', 'vercel.json:37; subsequent ZAP screenshots no longer list this alert.'],
  ['ZAP flagged a broad CSP source rule that permitted images from any HTTPS host.', 'CSP: Wildcard Directive', 'Replace broad image sources with the product image hosts found in the database.', 'Medium', 'Development team', 'Closed', 'vercel.json:37 lists specific image hosts; later ZAP screenshot shows no CSP wildcard alert.'],
  ['ZAP flagged unsafe inline styling in the earlier CSP.', 'CSP: style-src unsafe-inline', 'Move startup CSS into a local stylesheet and hash required Flutter-generated style elements.', 'Medium', 'Development team', 'Closed', 'web/index.html:20 and vercel.json:37. Current policy still allows inline style attributes; verify functional need.'],
  ['The app previously returned Access-Control-Allow-Origin: * in a ZAP response.', 'Cross-Domain Misconfiguration', 'Restrict the app response header to its Vercel origin.', 'Medium', 'Development team', 'Closed', 'vercel.json:41. This covers the Vercel app; Supabase Edge Functions have separate CORS settings.'],
  ['The initial scan found responses without a frame protection header.', 'Missing Anti-clickjacking Header', 'Set frame-ancestors none and X-Frame-Options DENY.', 'Medium', 'Development team', 'Closed', 'vercel.json:37-38; later ZAP screenshots no longer list the alert.'],
  ['An external script in the original page lacked an integrity attribute.', 'Sub Resource Integrity Attribute Missing', 'Remove the external passkeys script and load local startup scripts.', 'Medium', 'Development team', 'Closed', 'web/index.html:37-38 and security commit 777f5d1; later ZAP screenshots no longer list the alert.'],
  ['The app loaded a third-party JavaScript file in the original page.', 'Cross-Domain JavaScript Source File Inclusion', 'Remove the third-party script reference from the app entry page.', 'Low', 'Development team', 'Closed', 'web/index.html:37-38; current entry page loads local scripts.'],
  ['The initial scan found responses without the nosniff header.', 'X-Content-Type-Options Header Missing', 'Set X-Content-Type-Options to nosniff on Vercel responses.', 'Low', 'Development team', 'Closed', 'vercel.json:39; later ZAP screenshots no longer list the alert.'],
  ['ZAP flagged comments in responses; the alert detail was not supplied.', 'Information Disclosure - Suspicious Comments', 'Review the flagged response and remove comments only if they expose sensitive details.', 'Informational', 'Development team', 'In Progress', 'Earlier screenshot listed this alert; no response evidence was supplied for validation.'],
  ['ZAP flagged missing HSTS on a Google Fonts file, a third-party host.', 'Strict-Transport-Security Header Not Set', 'Record as a third-party finding and verify the app origin separately.', 'Low', 'Third-party provider', 'In Progress', 'The supplied ZAP detail names fonts.gstatic.com, not the Inventory Plus domain.'],
  ['ZAP matched a Unix-like number in compiled Flutter JavaScript.', 'Timestamp Disclosure - Unix', 'Review the matched value and classify the reported instance as a false positive.', 'Low', 'Security reviewer', 'Closed', 'ZAP detail named main.dart.js; the supplied screenshot marks confidence False Positive.'],
  ['ZAP identified this as a JavaScript-driven web application.', 'Modern Web Application', 'Use the Client Spider when scanning dynamic routes; no code change is required.', 'Informational', 'Security reviewer', 'Closed', 'Informational scan classification, not a vulnerability.'],
  ['ZAP suggested reviewing the cache policy on five responses.', 'Re-examine Cache-control Directives', 'Check whether flagged responses contain user-specific data and apply no-store where needed.', 'Informational', 'Development team', 'In Progress', 'Latest supplied ZAP screenshot still lists this alert; vercel.json uses public, max-age=0, must-revalidate.'],
  ['ZAP observed a response retrieved from a cache.', 'Retrieved from Cache', 'Confirm that the cached response has no personal or session data.', 'Informational', 'Development team', 'In Progress', 'Latest supplied ZAP screenshot still lists this alert; response content needs review.'],
];

for (let i = 0; i < rows.length; i++) {
  const row = 10 + i;
  const [description, type, solution, risk, owner, status, note] = rows[i];
  sheet.getRange(`A${row}:I${row}`).values = [[
    `ID-${String(i + 1).padStart(3, '0')}`,
    description,
    type,
    solution,
    risk,
    owner,
    status,
    reviewed,
    note,
  ]];
}
sheet.getRange('I10:I23').format.wrapText = true;
sheet.getRange('I10:I23').format.horizontalAlignment = 'left';
sheet.getRange('I10:I23').format.verticalAlignment = 'center';

workbook.recalculate();
const filled = await workbook.inspect({ kind: 'region', sheetId: sheet.name, range: 'A9:I24', maxChars: 3000 });
console.log(filled.ndjson);
const errorScan = await workbook.inspect({ kind: 'match', searchTerm: '#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A|#NUM!|#NULL!', options: { useRegex: true, maxResults: 20 }, summary: 'final formula error scan' });
console.log(errorScan.ndjson);
const after = await workbook.render({ sheetName: sheet.name, range: 'A1:I17', scale: 1.2, format: 'png' });
await fs.writeFile(`${outputDir}/after.png`, new Uint8Array(await after.arrayBuffer()));
const output = await SpreadsheetFile.exportXlsx(workbook);
await output.save(savedPath);
