import fs from 'node:fs/promises';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';

const packageDir = 'C:/Program Files/WindowsApps/OpenAI.CodexPrimaryRuntime.v26-1209-1414-0_26.1209.1414.0_x64__3k8sg7r9htsxt/dependencies/node/node_modules';
const requireFromBundle = createRequire(`${packageDir}/index.js`);
const { FileBlob, SpreadsheetFile } = await import(pathToFileURL(requireFromBundle.resolve('@oai/artifact-tool')).href);

const inputPath = 'C:/Users/WINDOWS11/Downloads/Async.Co - Inventory Plus.xlsx';
const outputDir = 'C:/Users/WINDOWS11/Documents/GitHub/Inventory_Plus_Capstone_v3/outputs/01a2549b-b03a-7ca3-90b7-106c0e3afbf1';
const outputPath = `${outputDir}/Async.Co - InventoryPlus_Dev_Copy.xlsx`;
const workbook = await SpreadsheetFile.importXlsx(await FileBlob.load(inputPath));
const sheet = workbook.worksheets.getItemAt(0);

if (process.argv[2] === 'preview') {
  const image = await workbook.render({ sheetName: sheet.name, range: 'G9:I14', scale: 1.2, format: 'png' });
  await fs.writeFile(`${outputDir}/async-before.png`, new Uint8Array(await image.arrayBuffer()));
  process.exit(0);
}

const notes = [
  'CSP limits which scripts, styles and other resources a page may load. Added it to Vercel responses in vercel.json; later app scans cleared this alert.',
  'The earlier policy allowed images from any HTTPS host. Replaced that rule with known product-image hosts; the later app scan cleared this alert.',
  'Inline styles weaken CSP. Moved startup CSS to a local file and allowed required Flutter style elements by hash. Inline style attributes remain permitted.',
  'Vercel returned a wildcard CORS header. Restricted its header to the app origin. The separate Supabase REST wildcard alert is not fixed by this change.',
  "Without frame protection, another site could embed the app. Added frame-ancestors 'none' and X-Frame-Options DENY; later app scans cleared this alert.",
  'An external script lacked an integrity hash. Removed that remote passkeys script and loaded startup scripts locally; the later app scan cleared this alert.',
  'A third-party script can change outside our control. Removed the remote passkeys bundle from index.html; the current startup scripts are local.',
  'Without nosniff, browsers may misread a response as another file type. Added X-Content-Type-Options: nosniff; later app scans cleared this alert.',
  'ZAP found comments that might reveal details. The tracker marks this Closed, but no response evidence was supplied; confirm the comments are harmless or removed.',
  'ZAP flagged Google Fonts, not the Inventory Plus domain. Closed as a third-party header finding; our deployment cannot set Google Fonts headers.',
  'ZAP read 1779033703 in Flutter JavaScript as a Unix time. It is SHA-256 constant 0x6A09E667; this instance is a false positive and needs no code change.',
  'ZAP identified a JavaScript-driven app, not an exploit. Closed as informational; use Client Spider to cover dynamic routes.',
  'ZAP asks if caching could expose private data. Vercel app files revalidate on use; closed for public static content only. The five URLs were not verified individually.',
  'ZAP saw a cached response. This is expected for public files; closed as informational, subject to confirming the specific response contains no user data.',
];

sheet.getRange('I10:I23').values = notes.map(note => [note]);
sheet.getRange('I10:I23').format.wrapText = true;
for (let row = 10; row <= 23; row++) {
  sheet.getRange(`A${row}:I${row}`).format.rowHeight = Math.max(72, sheet.getRange(`A${row}:I${row}`).format.rowHeight ?? 0);
}

workbook.recalculate();
const check = await workbook.inspect({ kind: 'region', sheetId: sheet.name, range: 'G10:I23', maxChars: 3000 });
console.log(check.ndjson);
const image = await workbook.render({ sheetName: sheet.name, range: 'G18:I23', scale: 1.2, format: 'png' });
await fs.writeFile(`${outputDir}/async-after.png`, new Uint8Array(await image.arrayBuffer()));
const result = await SpreadsheetFile.exportXlsx(workbook);
await result.save(outputPath);
