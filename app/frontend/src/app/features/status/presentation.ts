import type { MapId } from './infrastructure';

export const views = [
  { id: '', name: 'Arquitectura', icon: 'network' },
  { id: 'recursos', name: 'Recursos HCL', icon: 'code' },
  { id: 'plan', name: 'Plan de cambios', icon: 'plan' },
  { id: 'comparar', name: 'Comparar', icon: 'compare' },
] as const;
export type View = (typeof views)[number]['id'];

interface Step {
  title: string;
  text: string;
  view?: View;
  selected?: MapId;
  exercise?: 'persistence' | 'port';
}

export const steps: readonly Step[] = [
  {
    title: 'Infraestructura como código',
    selected: 'terraform',
    text: 'Terraform describe el estado deseado en archivos HCL. Este panel forma parte de la infraestructura que estás explorando.',
  },
  {
    title: 'Terraform y Docker local',
    selected: 'docker',
    text: 'El proveedor Docker crea recursos en el equipo local. Pulsa cada componente para descubrir su función.',
  },
  {
    title: 'Del código al recurso',
    selected: 'web',
    view: 'recursos',
    text: 'El bloque ports publica HTTP solo en 127.0.0.1. Compara la definición de NGINX con la de la API.',
  },
  {
    title: 'Módulos y dependencias',
    selected: 'postgres',
    view: 'recursos',
    text: 'Sigue las referencias de PostgreSQL al volumen, la red y las credenciales. Las dependencias de creación no equivalen al tráfico HTTP.',
  },
  {
    title: 'Tres capas',
    selected: 'api',
    text: 'Angular se ejecuta en el navegador. NGINX sirve la interfaz y reenvía las consultas a Express. Solo la API consulta PostgreSQL.',
  },
  {
    title: 'Segmentación de redes',
    selected: 'backend',
    text: 'La API pertenece a ambas redes. Selecciona la red frontend y la interna para ver qué servicios comparten cada una.',
  },
  {
    title: 'Comprobar conectividad',
    text: 'Pulsa Actualizar. Los pulsos muestran el recorrido lógico; la disponibilidad procede de las respuestas reales de información y salud.',
  },
  {
    title: 'Persistencia del registro',
    view: 'comparar',
    exercise: 'persistence',
    text: 'Marca un testigo en Registros y guarda aquí una referencia antes de recrear un contenedor. El último paso compara la instancia y el UUID.',
  },
  {
    title: 'Idempotencia',
    view: 'plan',
    text: 'En un entorno estable, repite el plan sin cambiar variables e importa el resultado. Cero acciones indica que Terraform no necesita modificar recursos.',
  },
  {
    title: 'Cambio declarativo',
    view: 'plan',
    exercise: 'port',
    text: 'Propón el puerto 8090 en la terminal e importa el nuevo resumen. Observa qué recursos cambiarían sin aplicar el plan.',
  },
  {
    title: 'Desviación y recuperación',
    view: 'plan',
    text: 'En dev, contrasta la desviación con un plan sin puerto alternativo. Tras una recuperación autorizada en la terminal, vuelve a comprobar los servicios.',
  },
  {
    title: 'Antes y después',
    view: 'comparar',
    text: 'Compara la instancia actual con tu referencia y busca el testigo. El cambio de identificador indica otra instancia, no la causa de la recreación.',
  },
];
