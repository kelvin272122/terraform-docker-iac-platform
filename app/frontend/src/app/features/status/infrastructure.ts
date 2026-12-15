import { CATALOG } from '../../core/catalog.generated';
import type { IconName } from '../../shared/icon';

export type ResourceId = keyof typeof CATALOG.resources;
export type MapId = ResourceId | 'terraform' | 'docker' | 'browser' | 'angular';
export const resourceIds = Object.keys(CATALOG.resources) as ResourceId[];
export const definitions: Record<MapId, { name: string; icon: IconName; description: string }> = {
  terraform: {
    name: 'Terraform',
    icon: 'terraform',
    description:
      'La CLI local lee el HCL y compara la configuración con el estado y los recursos del proveedor. El plan propone cambios; solo apply los ejecuta.',
  },
  docker: {
    name: 'Docker Engine',
    icon: 'docker',
    description:
      'El proveedor Docker administra redes, volumen y contenedores. Las tres imágenes se preparan antes y Terraform las consulta como fuentes de datos.',
  },
  browser: {
    name: 'Navegador',
    icon: 'home',
    description:
      'En el despliegue, el navegador accede a NGINX en 127.0.0.1. El puerto publicado depende del entorno. Las solicitudes usan el mismo origen.',
  },
  angular: {
    name: 'Angular',
    icon: 'code',
    description:
      'NGINX entrega la interfaz compilada. Angular se ejecuta en el navegador y consulta /api/info y /api/health en paralelo.',
  },
  web: {
    name: 'NGINX',
    icon: 'box',
    description:
      'Único contenedor con puerto publicado en 127.0.0.1. Escucha en 8080, sirve Angular y reenvía /api a api:3000 por la red frontend.',
  },
  api: {
    name: 'API Express',
    icon: 'server',
    description:
      'Node.js recibe HTTP en el puerto interno 3000 y conecta las dos redes. /api/health ejecuta SELECT 1 en PostgreSQL para verificar la conexión.',
  },
  postgres: {
    name: 'PostgreSQL',
    icon: 'database',
    description:
      'PostgreSQL 17 escucha en 5432 dentro de la red backend, sin publicar el puerto. Guarda los datos en el volumen montado en /var/lib/postgresql/data.',
  },
  frontend: {
    name: 'Red frontend',
    icon: 'network',
    description:
      'Red bridge para NGINX y la API. El proxy encuentra la API por su alias de red. PostgreSQL no pertenece a esta red.',
  },
  backend: {
    name: 'Red backend',
    icon: 'lock',
    description:
      'Red interna compartida por la API y PostgreSQL. NGINX no pertenece a esta red. El navegador nunca se conecta directamente a la base de datos.',
  },
  data: {
    name: 'Volumen',
    icon: 'layers',
    description:
      'El volumen pgdata tiene un ciclo de vida independiente del contenedor. Los datos sobreviven a su recreación si se reutiliza el volumen. Destruir el entorno también elimina el volumen.',
  },
  admin: {
    name: 'Credencial administrativa',
    icon: 'lock',
    description:
      'Terraform genera una contraseña por entorno para la administración de PostgreSQL. El valor no se publica en el catálogo.',
  },
  app: {
    name: 'Credencial de aplicación',
    icon: 'lock',
    description:
      'La API usa una credencial independiente, sin privilegios administrativos. El catálogo solo describe su declaración.',
  },
  workspace_guard: {
    name: 'Control de entorno',
    icon: 'layers',
    description:
      'La precondición exige que el workspace de Terraform coincida con el entorno declarado en el archivo de variables. Dev y prod conservan estados independientes.',
  },
};

export function resourceFor(id: MapId): ResourceId | null {
  if (id === 'angular') return 'web';
  if (id === 'terraform') return 'workspace_guard';
  return id === 'browser' || id === 'docker' ? null : id;
}

export function related(id: MapId | null): Set<MapId> {
  if (!id) return new Set();
  const neighbors = new Set<MapId>([id]);
  const group = resourceFor(id);
  if (group) {
    neighbors.add(group);
    for (const key of resourceIds) {
      if (
        CATALOG.resources[key].dependencies.some((dep) => dep === group) ||
        CATALOG.resources[group].dependencies.some((dep) => dep === key)
      )
        neighbors.add(key);
    }
  }
  const links: MapId[][] = [
    ['browser', 'angular', 'web'],
    ['web', 'api'],
    ['terraform', 'docker', 'workspace_guard'],
    ['docker', 'web', 'api', 'postgres', 'data', 'frontend', 'backend'],
  ];
  for (const link of links) {
    if (link[0] === id) link.forEach((key) => neighbors.add(key));
    if (link.includes(id)) neighbors.add(link[0]);
  }
  return neighbors;
}
