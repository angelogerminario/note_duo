import 'package:xml/xml.dart';

/// WebDAV's, CalDAV's and the two calendar servers' namespaces.
const davNs = 'DAV:';
const calNs = 'urn:ietf:params:xml:ns:caldav';
const csNs = 'http://calendarserver.org/ns/';
const appleNs = 'http://apple.com/ns/ical/';

/// One `<response>` of a 207 Multi-Status (RFC 4918 §13): its resource and the properties the
/// server found (those under a 2xx `propstat`), by `{namespace}name`.
final class DavResponse {
  const DavResponse(this.href, this.props, {this.status});

  /// The resource, resolved against the request's address.
  final Uri href;
  final Map<String, XmlElement> props;

  /// The response's own status, when it gives one instead of `propstat`s (a 404 of a resource
  /// gone).
  final int? status;

  XmlElement? prop(String namespace, String name) => props['{$namespace}$name'];

  /// The text of property [name], trimmed; null when missing or empty.
  String? text(String namespace, String name) {
    final t = prop(namespace, name)?.innerText.trim();
    return t == null || t.isEmpty ? null : t;
  }

  /// The address in property [name]'s first `<href>` (a principal, a calendar home).
  Uri? hrefIn(String namespace, String name) {
    final h = prop(namespace, name)?.findElements('href', namespace: davNs).firstOrNull?.innerText.trim();
    return h == null || h.isEmpty ? null : href.resolve(h);
  }
}

/// [body]'s responses; [base] resolves their `href`s. [FormatException] when it isn't XML.
List<DavResponse> readMultistatus(String body, Uri base) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(body);
  } on XmlException catch (e) {
    throw FormatException('The server’s answer isn’t XML: ${e.message}');
  }
  return [
    for (final r in doc.findAllElements('response', namespace: davNs))
      if (r.getElement('href', namespace: davNs)?.innerText.trim() case final href? when href.isNotEmpty)
        DavResponse(base.resolve(href), {
          for (final ps in r.findElements('propstat', namespace: davNs))
            if (_ok(_status(ps.getElement('status', namespace: davNs)?.innerText)))
              for (final prop in ps.findElements('prop', namespace: davNs))
                for (final e in prop.childElements) '{${e.namespaceUri ?? ''}}${e.localName}': e,
        }, status: _status(r.getElement('status', namespace: davNs)?.innerText)),
  ];
}

bool _ok(int? status) => status != null && status >= 200 && status < 300;

/// `HTTP/1.1 200 OK` → 200.
int? _status(String? line) => switch (RegExp(r'\b(\d{3})\b').firstMatch(line ?? '')) {
  final m? => int.parse(m[1]!),
  null => null,
};

/// A PROPFIND asking for [props] (`(namespace, name)`).
String propfind(List<(String, String)> props) =>
    _envelope('propfind', davNs, '<d:prop>${_props(props)}</d:prop>');

/// A calendar-query REPORT (RFC 4791 §7.8) for the events overlapping [from]–[to], with their
/// ETags and text.
String eventsQuery(DateTime from, DateTime to) => _envelope(
  'calendar-query',
  calNs,
  '<d:prop><d:getetag/><c:calendar-data/></d:prop>'
      '<c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">'
      '<c:time-range start="${utcStamp(from)}" end="${utcStamp(to)}"/>'
      '</c:comp-filter></c:comp-filter></c:filter>',
);

/// A calendar-multiget REPORT (RFC 4791 §7.9) for [hrefs]' ETags and text.
String eventsMultiget(Iterable<Uri> hrefs) => _envelope(
  'calendar-multiget',
  calNs,
  '<d:prop><d:getetag/><c:calendar-data/></d:prop>'
      '${[for (final h in hrefs) '<d:href>${_escape(h.path)}</d:href>'].join()}',
);

/// [t] in UTC as iCalendar writes it: `20261202T130000Z`.
String utcStamp(DateTime t) {
  final u = t.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

const _prefixes = {davNs: 'd', calNs: 'c', csNs: 'cs', appleNs: 'a'};

String _props(List<(String, String)> props) =>
    [for (final (ns, name) in props) '<${_prefixes[ns]}:$name/>'].join();

String _envelope(String root, String rootNs, String inner) {
  final prefix = _prefixes[rootNs]!;
  final xmlns = [for (final MapEntry(:key, :value) in _prefixes.entries) 'xmlns:$value="$key"'].join(' ');
  return '<?xml version="1.0" encoding="utf-8"?>\n<$prefix:$root $xmlns>$inner</$prefix:$root>';
}

String _escape(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
