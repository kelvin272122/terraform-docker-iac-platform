import { Component, input } from '@angular/core';

@Component({
  selector: 'iac-node-art',
  host: { 'aria-hidden': 'true' },
  templateUrl: './map-node.html',
  styles: `
    :host {
      display: block;
      width: var(--art, 88px);
      flex: none;
    }
    svg {
      display: block;
      width: 100%;
      overflow: visible;
      filter: drop-shadow(0 5px 4px #26376619);
    }
  `,
})
export class MapNode {
  readonly kind = input.required<string>();
}
