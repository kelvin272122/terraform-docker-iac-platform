import { parsePlan, type PlanSummary } from './plan-summary';

function stablePlan(): PlanSummary {
  return {
    schema: 'iac-plan/1',
    environment: 'dev',
    version: '0.2.0',
    generatedAt: '2026-12-14T15:34:00Z',
    port: 8080,
    proposedPort: null,
    changed: false,
    resources: [],
    totals: { create: 0, update: 0, delete: 0 },
    drift: [{ address: 'module.app.docker_container.api', action: 'update' }],
  };
}

function portChange(): PlanSummary {
  return {
    ...stablePlan(),
    proposedPort: 8090,
    changed: true,
    resources: [{ address: 'module.app.docker_container.web', action: 'replace' }],
    totals: { create: 1, update: 0, delete: 1 },
  };
}

describe('Terraform plan import', () => {
  it('keeps refresh differences separate from actionable changes', () => {
    const plan = parsePlan(JSON.stringify(stablePlan()));
    expect(plan?.changed).toBe(false);
    expect(plan?.resources).toEqual([]);
    expect(plan?.drift).toHaveLength(1);
  });

  it('counts both sides of a replacement, without inventing a second resource', () => {
    const plan = parsePlan(JSON.stringify(portChange()));
    expect(plan?.resources).toHaveLength(1);
    expect(plan?.totals).toEqual({ create: 1, update: 0, delete: 1 });
  });

  it.each([
    ['a missing deletion', { totals: { create: 1, update: 0, delete: 0 } }],
    ['a false no-change flag', { changed: false }],
    ['an unknown environment', { environment: 'default' }],
    ['an invalid port', { proposedPort: 65536 }],
    ['an impossible date', { generatedAt: '2026-02-31T15:34:00Z' }],
    ['a full state attribute', { outputs: {} }],
    ['an unrecognized resource', { resources: [{ address: 'other.web', action: 'replace' }] }],
    ['an unexpected nested field', { drift: [{ ...stablePlan().drift[0], values: {} }] }],
    ['an unsupported action', { drift: [{ ...stablePlan().drift[0], action: 'toString' }] }],
    ['duplicate addresses', { drift: [...stablePlan().drift, ...stablePlan().drift] }],
  ])('rejects %s', (_, override) => {
    expect(parsePlan(JSON.stringify({ ...portChange(), ...override }))).toBeNull();
  });
});
