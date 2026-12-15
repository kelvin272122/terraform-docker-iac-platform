import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';
import { RouterTestingHarness } from '@angular/router/testing';
import { routes } from '../../app.routes';

const witness = {
  id: '00000000-0000-4000-8000-000000000001',
  title: 'Dato de prueba',
  description: null,
  createdAt: '2026-12-14T15:34:00.000Z',
};
const info = (instanceId: string, environment = 'dev') => ({
  instanceId,
  environment,
  appVersion: '0.2.0',
  apiVersion: 'v1',
});

class Demo {
  private readonly http = TestBed.inject(HttpTestingController);
  constructor(private readonly harness: RouterTestingHarness) {}

  get text() {
    this.harness.detectChanges();
    return this.harness.routeNativeElement!.textContent;
  }

  async markWitness() {
    await this.harness.navigateByUrl('/registros');
    this.http.expectOne('/api/info').flush(info('api-1'));
    this.list('found');
    this.click('Marcar como testigo');
  }

  async compare() {
    await this.harness.navigateByUrl('/estado#comparar');
    this.respond(info('api-1'));
    this.click('Guardar referencia');
    this.list('found');
  }

  refresh(instance: ReturnType<typeof info> | null) {
    this.click('Actualizar');
    this.respond(instance);
  }

  list(result: 'found' | 'missing' | 'unavailable') {
    this.harness.detectChanges();
    const request = this.http.expectOne({ method: 'GET', url: '/api/records' });
    if (result === 'unavailable') {
      request.flush({}, { status: 503, statusText: 'Unavailable' });
    } else {
      const items = result === 'found' ? [witness] : [];
      request.flush({ items, total: items.length });
    }
    this.harness.detectChanges();
  }

  private respond(instance: ReturnType<typeof info> | null) {
    const request = this.http.expectOne('/api/info');
    if (instance) request.flush(instance);
    else request.flush({}, { status: 502, statusText: 'Bad Gateway' });
    this.http.expectOne('/api/health').flush({
      api: 'up',
      database: 'up',
      status: 'ok',
      checkedAt: witness.createdAt,
    });
    this.harness.detectChanges();
  }

  private click(label: string) {
    this.harness.detectChanges();
    const buttons = Array.from(this.harness.routeNativeElement!.querySelectorAll('button'));
    const button = buttons.find((candidate) => candidate.textContent?.trim() === label);
    if (!button || button.disabled) throw Error(`Acción no disponible: ${label}`);
    button.click();
    this.harness.detectChanges();
  }
}

describe('Deployment comparison', () => {
  let demo: Demo;
  beforeEach(async () => {
    sessionStorage.clear();
    TestBed.configureTestingModule({
      providers: [provideRouter(routes), provideHttpClient(), provideHttpClientTesting()],
    });
    demo = new Demo(await RouterTestingHarness.create());
    await demo.markWitness();
    await demo.compare();
  });
  afterEach(() => {
    sessionStorage.clear();
    TestBed.inject(HttpTestingController).verify();
  });

  it('compares API instances and checks the saved UUID again after a refresh', () => {
    demo.refresh(info('api-2'));
    demo.list('found');
    expect(demo.text).toContain('instancia diferente');
    expect(demo.text).toContain('mismo UUID');
  });

  it('does not conflate a missing witness with a failed lookup', () => {
    demo.refresh(info('api-2'));
    demo.list('missing');
    expect(demo.text).toContain('no aparece');
    demo.refresh(info('api-2'));
    demo.list('unavailable');
    expect(demo.text).toContain('No se pudo comprobar');
    expect(demo.text).not.toContain('no aparece');
  });

  it('never compares against stale metadata or reports a stale match', () => {
    demo.refresh(null);
    expect(demo.text).toContain('Sin verificar');
    expect(demo.text).not.toContain('mismo UUID');
    expect(demo.text).not.toContain('mismo identificador');
  });

  it('keeps the dev witness and reference out of prod', () => {
    demo.refresh(info('api-prod', 'prod'));
    expect(demo.text).not.toContain(witness.id);
    expect(demo.text).not.toContain('api-1');
    expect(demo.text).toContain('Guardar referencia');
  });
});
