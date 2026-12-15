import { Injectable, signal } from '@angular/core';
import { CATALOG } from '../../core/catalog.generated';
import type { Environment } from '../../core/deployment-session';

export const actionLabels = {
  create: 'Crear',
  update: 'Modificar',
  delete: 'Destruir',
  replace: 'Reemplazar',
} as const;

interface Change {
  address: string;
  action: keyof typeof actionLabels;
}

export interface PlanSummary {
  schema: 'iac-plan/1';
  environment: Environment;
  version: string;
  generatedAt: string;
  port: number;
  proposedPort: number | null;
  changed: boolean;
  resources: Change[];
  drift: Change[];
  totals: { create: number; update: number; delete: number };
}

const addresses = new Set<string>(Object.values(CATALOG.resources).map((r) => r.address));
const validPort = (n: number) => Number.isInteger(n) && n >= 1024 && n <= 65535;
function exactKeys(value: unknown, keys: string[]): boolean {
  return (
    !!value &&
    typeof value === 'object' &&
    !Array.isArray(value) &&
    Object.keys(value).length === keys.length &&
    keys.every((key) => Object.hasOwn(value, key))
  );
}

function validChanges(changes: Change[]): boolean {
  return (
    Array.isArray(changes) &&
    changes.length <= addresses.size &&
    changes.every(
      (change) =>
        exactKeys(change, ['address', 'action']) &&
        addresses.has(change.address) &&
        typeof change.action === 'string' &&
        Object.hasOwn(actionLabels, change.action),
    ) &&
    new Set(changes.map((change) => change.address)).size === changes.length
  );
}

export function parsePlan(text: string): PlanSummary | null {
  if (text.length > 8192) return null;
  let plan: PlanSummary;
  try {
    plan = JSON.parse(text);
  } catch {
    return null;
  }
  if (
    !exactKeys(plan, [
      'schema',
      'environment',
      'version',
      'generatedAt',
      'port',
      'proposedPort',
      'changed',
      'resources',
      'drift',
      'totals',
    ]) ||
    plan.schema !== 'iac-plan/1' ||
    !['dev', 'prod'].includes(plan.environment) ||
    typeof plan.version !== 'string' ||
    !/^\d+\.\d+\.\d+([-.+][\w.-]+)?$/.test(plan.version) ||
    typeof plan.generatedAt !== 'string' ||
    !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(plan.generatedAt) ||
    !Number.isFinite(Date.parse(plan.generatedAt)) ||
    new Date(plan.generatedAt).toISOString() !== plan.generatedAt.replace('Z', '.000Z') ||
    !validPort(plan.port) ||
    !(plan.proposedPort === null || validPort(plan.proposedPort)) ||
    typeof plan.changed !== 'boolean' ||
    !validChanges(plan.resources) ||
    !validChanges(plan.drift) ||
    !exactKeys(plan.totals, ['create', 'update', 'delete']) ||
    (!plan.changed && plan.resources.length)
  )
    return null;
  const count = (action: Change['action']) =>
    plan.resources.filter((r) => r.action === action).length;
  if (
    plan.totals.create !== count('create') + count('replace') ||
    plan.totals.update !== count('update') ||
    plan.totals.delete !== count('delete') + count('replace')
  )
    return null;
  return plan;
}

@Injectable({ providedIn: 'root' })
export class PlanStore {
  readonly imported = signal<PlanSummary | null>(null);
  readonly fallback = signal<Environment>('dev');
}
