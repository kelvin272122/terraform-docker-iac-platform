import { Injectable, signal } from '@angular/core';
import { FRONTEND_VERSION } from './frontend-version.generated';
import { isApiInfo } from './http/runtime-guards';
import type { ApiInfo } from './models/api-info.model';

export type Environment = ApiInfo['environment'];
interface Reference extends ApiInfo {
  readonly capturedAt: string;
  readonly frontend: string;
  readonly witness: string | null;
}
interface SessionData {
  readonly witness: string | null;
  readonly reference: Reference | null;
}

const key = (env: Environment) => `iac.demo.v1.${env}`;
const validId = (id: unknown) =>
  id === null || (typeof id === 'string' && /^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i.test(id));

function restore(env: Environment): SessionData {
  try {
    const data: SessionData = JSON.parse(sessionStorage.getItem(key(env)) ?? 'null');
    const ref = data?.reference;
    if (
      data &&
      validId(data.witness) &&
      (ref === null ||
        (isApiInfo(ref) &&
          ref.environment === env &&
          typeof ref.frontend === 'string' &&
          typeof ref.capturedAt === 'string' &&
          Number.isFinite(Date.parse(ref.capturedAt)) &&
          validId(ref.witness)))
    )
      return data;
  } catch {
    // El navegador puede bloquear el almacenamiento de la pestaña.
  }
  return { witness: null, reference: null };
}

@Injectable({ providedIn: 'root' })
export class DeploymentSession {
  private readonly data = signal({ dev: restore('dev'), prod: restore('prod') });
  readonly temporary = signal(false);

  for(env: Environment): SessionData {
    return this.data()[env];
  }

  mark(env: Environment, id: string | null): void {
    if (validId(id)) this.save(env, { ...this.for(env), witness: id });
  }

  capture(info: ApiInfo, checkedAt: string): void {
    const { environment, apiVersion, instanceId, appVersion } = info;
    const { witness } = this.for(environment);
    this.save(environment, {
      witness,
      reference: {
        environment,
        apiVersion,
        instanceId,
        appVersion,
        witness,
        frontend: FRONTEND_VERSION,
        capturedAt: checkedAt,
      },
    });
  }

  clearReference(env: Environment): void {
    this.save(env, { ...this.for(env), reference: null });
  }

  private save(env: Environment, data: SessionData): void {
    this.data.update((current) => ({ ...current, [env]: data }));
    try {
      sessionStorage.setItem(key(env), JSON.stringify(data));
    } catch {
      this.temporary.set(true);
    }
  }
}
