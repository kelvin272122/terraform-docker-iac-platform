import { Component, computed, input, output } from '@angular/core';
import { CATALOG } from '../../core/catalog.generated';
import { Icon } from '../../shared/icon';
import { definitions, resourceFor, resourceIds, type MapId } from './infrastructure';

@Component({
  selector: 'iac-resource-panel',
  imports: [Icon],
  templateUrl: './resource-panel.html',
  styleUrl: './resource-panel.scss',
})
export class ResourcePanel {
  readonly selected = input.required<MapId>();
  readonly explorer = input(false);
  readonly select = output<MapId>();
  readonly close = output<void>();
  protected readonly definitions = definitions;
  protected readonly groups = [...CATALOG.modules, 'root'].map((module) => ({
    name: module === 'root' ? 'Módulo raíz' : `module.${module}`,
    keys: resourceIds.filter((id) => CATALOG.resources[id].module === module),
  }));
  protected readonly catalog = CATALOG.resources;
  protected readonly resource = computed(() => {
    const id = resourceFor(this.selected());
    return id && CATALOG.resources[id];
  });
  protected readonly lines = computed(() => {
    let previous = 0;
    return this.resource()?.code.map(([number, text]) => {
      const gap = previous && number > previous + 1;
      previous = number;
      const tokens = text.split(/("[^"]*"|\b(?:resource|true|false|\d+)\b|[\w.]+\.[\w.]+)/g);
      return { number, gap, tokens };
    });
  });
}
