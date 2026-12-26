```mermaid
flowchart LR
  A[Write] --> B{Online?}
  B -- yes --> C[Sync]
  B -- no --> D[Keep here]
```

```mermaid
sequenceDiagram
  Phone->>GitHub: push
  GitHub-->>Mac: pull
```

```mermaid
pie title A day
  "Sleep" : 8
  "Work" : 8
  "Rest" : 8
```

```mermaid
gantt
  title A trip
  dateFormat YYYY-MM-DD
  Book :a, {{+0}}, 3d
  Pack :b, after a, 2d
  Travel :c, after b, 5d
```

Wrong on purpose:

```mermaid
this is not a diagram
```
