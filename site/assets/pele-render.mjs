// Mermaid -> SVG through Pele. Reads Mermaid source on stdin, writes SVG on
// stdout, exits 1 with a message on stderr when the source does not parse.
import { readFileSync } from 'node:fs';
import { render } from 'pele';

const source = readFileSync(0, 'utf8');
const idPrefix = (process.argv[2] || 'pele').replace(/[^A-Za-z0-9_-]/g, '') || 'pele';

try {
  const { svg } = render(source, { idPrefix, responsive: true, fontFamily: 'Inter, system-ui, sans-serif',
                                   fontFamilyMono: '"JetBrains Mono", monospace' });
  process.stdout.write(svg);
} catch (error) {
  process.stderr.write(`${error && error.message ? error.message : error}\n`);
  process.exit(1);
}
