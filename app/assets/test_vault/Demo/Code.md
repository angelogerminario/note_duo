In a line: `print('hi')`.

```dart
class Note {
  const Note(this.title);
  final String title; // its name
}
```

```swift
struct Note: Identifiable {
    let id = UUID()
    var title: String
}
```

```python
def fib(n: int) -> int:
    return n if n < 2 else fib(n - 1) + fib(n - 2)
```

```js
const ok = (a, b) => a !== b && a <= b || a >= b;
```

```json
{ "name": "Note Duo", "tags": ["a", "b"], "ok": true }
```

```sql
SELECT title FROM notes WHERE tag = 'duo' ORDER BY modified DESC;
```

```html
<p class="note">Hello <b>world</b></p>
```

```bash
for f in *.md; do echo "$f"; done
```

A long line:

```dart
final aVeryLongLine = 'It goes on and on so the block has to scroll or wrap on a phone, and on a small window too.';
```

No language:

```
plain text
```

A fence inside a fence:

````markdown
```dart
print('inside');
```
````
