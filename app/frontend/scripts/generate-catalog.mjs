// Extractos públicos para este laboratorio. Nunca recorrer estados, planes ni outputs.
import { readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';

const infra = resolve(import.meta.dirname, '../../../infra');
const read = (file) => readFile(resolve(infra, file), 'utf8');
const types = {
  'terraform_data.workspace_guard': 'workspace_guard',
  'module.network.docker_network.frontend': 'frontend',
  'module.network.docker_network.backend': 'backend',
  'module.database.docker_volume.data': 'data',
  'module.database.random_password.admin': 'admin',
  'module.database.random_password.app': 'app',
  'module.database.docker_container.postgres': 'postgres',
  'module.app.docker_container.api': 'api',
  'module.app.docker_container.web': 'web',
};
// Lista cerrada de expresiones públicas. No se publican bloques env ni scripts.
const allowed = [
  /^name\s+=\s+"\$\{var.prefix\}-(frontend-net|backend-net|pgdata|postgres|web|api)"$/,
  /^name\s+=\s+var\.(frontend|backend)_network$/,
  /^image\s+=\s+data\.docker_image\.(web|api|postgres)\.id$/,
  /^(driver\s+=\s+"bridge"|ip\s+=\s+"127\.0\.0\.1"|restart\s+=\s+"unless-stopped")$/,
  /^(internal|external|length|special|memory|read_only|wait)\s+=\s+(true|false|\d+|var.host_port)$/,
  /^(networks_advanced|ports|volumes|lifecycle|precondition) \{$/,
  /^aliases\s+=\s+\["(api|postgres)"\]$/,
  /^volume_name\s+=\s+docker_volume\.data\.name$/,
  /^container_path\s+=\s+"\/var\/lib\/postgresql\/data"$/,
  /^input\s+=\s+var\.environment$/,
  /^condition\s+=\s+terraform\.workspace == var\.environment$/,
  /^ignore_changes\s+=\s+\[ipv6\]$/,
];
const references = {
  'var.frontend_network': 'frontend',
  'var.backend_network': 'backend',
  'docker_volume.data.name': 'data',
  'var.db_host': 'postgres',
  'random_password.admin.result': 'admin',
  'random_password.app.result': 'app',
  'var.db_password': 'app',
};
const root = await read('main.tf');
const modules = Array.from(root.matchAll(/^module "(\w+)" \{/gm), (match) => match[1]);
if (modules.sort().join() !== 'app,database,network')
  throw Error('Revisar módulos del catálogo IaC.');
const resources = {};
const images = {};
for (const module of ['', ...modules]) {
  const path = module ? `modules/${module}/main.tf` : 'main.tf';
  const lines = (module ? await read(path) : root).split(/\r?\n/);
  for (const [start, header] of lines.entries()) {
    const image = /^data "docker_image" "(api|web|postgres)" \{$/.exec(header);
    if (image) {
      images[image[1]] = `module.${module}.data.docker_image.${image[1]}`;
      continue;
    }
    const match = /^resource "(\w+)" "(\w+)" \{$/.exec(header);
    if (!match) continue;
    const [, type, name] = match;
    const address = (module ? `module.${module}.` : '') + `${type}.${name}`;
    const id = types[address];
    if (!id || resources[id]) throw Error('Revisar recursos del catálogo IaC.');
    const end = lines.indexOf('}', start + 1);
    if (end < 0) throw Error(`Declaración incompleta en ${path}`);
    const code = [[start + 1, header]];
    const dependencies = new Set();
    const blocks = new Set([0]);
    for (let i = start + 1; i <= end; i++) {
      const line = lines[i].split('#')[0].trimEnd();
      for (const [ref, key] of Object.entries(references)) {
        if (line.includes(ref)) dependencies.add(key);
      }
      const indent = line.length - line.trimStart().length;
      if (allowed.some((pattern) => pattern.test(line.trim()))) {
        if (line.endsWith('{')) blocks.add(indent);
        code.push([i + 1, line]);
      } else if (line.trim() === '}' && blocks.delete(indent)) {
        code.push([i + 1, line]);
      }
    }
    const source = type === 'docker_container' ? images[id] : null;
    if (
      type === 'docker_container' &&
      (!source || !code.some(([, line]) => line.includes(`data.docker_image.${id}.id`)))
    )
      throw Error('Revisar referencias de imagen.');
    resources[id] = {
      address,
      type,
      module: module || 'root',
      path: `infra/${path}`,
      code,
      dependencies: [...dependencies],
      source,
    };
  }
}
if (Object.keys(types).length !== Object.keys(resources).length)
  throw Error('Catálogo IaC incompleto.');
const ports = {};
for (const environment of ['dev', 'prod']) {
  const vars = await read(`environments/${environment}.tfvars`);
  const port = Number(/^host_port\s*=\s*(\d+)\s*$/m.exec(vars)?.[1]);
  if (!Number.isInteger(port) || port < 1024 || port > 65535) throw Error('Puerto no válido.');
  ports[environment] = port;
}
await writeFile(
  resolve(import.meta.dirname, '../src/app/core/catalog.generated.ts'),
  `export const CATALOG = ${JSON.stringify({ modules, resources, ports }, null, 2)} as const;\n`,
);
