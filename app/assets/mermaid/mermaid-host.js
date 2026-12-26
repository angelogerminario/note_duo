(function () {
  "use strict";
  let counter = 0;
  const fontFamily = '-apple-system, "SF Pro Text", "Helvetica Neue", Helvetica, Arial, sans-serif';

  // [colors]: Mermaid's theme variables, the app's colours (lib/renderers/mermaid_look.dart).
  function configure(colors) {
    mermaid.initialize({
      startOnLoad: false,
      securityLevel: "strict",
      theme: "base",
      fontFamily: fontFamily,
      // SVG text labels (not HTML in <foreignObject>) so the result can be rasterized.
      htmlLabels: false,
      flowchart: { htmlLabels: false, useMaxWidth: false },
      sequence: { useMaxWidth: false },
      gantt: { useMaxWidth: false },
      class: { htmlLabels: false, useMaxWidth: false },
      state: { useMaxWidth: false },
      er: { useMaxWidth: false },
      journey: { useMaxWidth: false },
      pie: { useMaxWidth: false },
      mindmap: { useMaxWidth: false },
      themeVariables: Object.assign({}, colors, { fontFamily: fontFamily })
    });
  }

  function svgSize(svg) {
    const vb = svg.viewBox && svg.viewBox.baseVal;
    if (vb && vb.width > 0 && vb.height > 0) return { w: vb.width, h: vb.height };
    const box = svg.getBBox();
    return { w: Math.max(1, box.width), h: Math.max(1, box.height) };
  }

  function rasterize(markup, w, h, scale) {
    return new Promise(function (resolve, reject) {
      const img = new Image();
      img.onload = function () {
        try {
          const canvas = document.createElement("canvas");
          canvas.width = Math.max(1, Math.ceil(w * scale));
          canvas.height = Math.max(1, Math.ceil(h * scale));
          const ctx = canvas.getContext("2d");
          ctx.scale(scale, scale);
          ctx.drawImage(img, 0, 0, w, h);
          resolve(canvas.toDataURL("image/png").split(",")[1]);
        } catch (e) { reject(e); }
      };
      img.onerror = function () { reject(new Error("The diagram could not be converted to an image.")); };
      img.src = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(markup);
    });
  }

  // What the theme variables can't say: rounded boxes, a pie's legend rounded without rings, and
  // each slice's percent readable on its own colour.
  function finish(svg) {
    svg.querySelectorAll("rect.actor, .node rect, .cluster rect, .legend rect").forEach(function (r) {
      const most = r.closest(".legend") ? 5 : 8;
      if ((parseFloat(r.getAttribute("rx")) || 0) < most) {
        r.setAttribute("rx", String(most));
        r.setAttribute("ry", String(most));
      }
    });
    const slices = svg.querySelectorAll("path.pieCircle");
    svg.querySelectorAll("text.slice").forEach(function (t, i) {
      if (slices[i]) t.style.fill = readableOn(getComputedStyle(slices[i]).fill);
    });
  }

  function readableOn(fill) {
    const c = (fill.match(/[\d.]+/g) || []).map(Number);
    if (c.length < 3) return "currentColor";
    return (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) > 150 ? "#171717" : "#ffffff";
  }

  function cleanup(id) {
    // mermaid leaves temporary nodes behind on failure.
    ["d" + id, id].forEach(function (x) { const n = document.getElementById(x); if (n) n.remove(); });
    document.getElementById("host").innerHTML = "";
  }

  window.noteDuoRenderMermaid = async function (source, colors, maxWidth, scale) {
    configure(colors);
    const id = "noteduo-mermaid-" + (++counter);
    try {
      await mermaid.parse(source);
      const result = await mermaid.render(id, source);
      const host = document.getElementById("host");
      host.innerHTML = result.svg;
      const svg = host.querySelector("svg");
      if (!svg) throw new Error("Mermaid produced no SVG.");
      finish(svg);
      let size = svgSize(svg);
      let w = size.w, h = size.h;
      if (maxWidth > 0 && w > maxWidth) { h = h * maxWidth / w; w = maxWidth; }
      svg.setAttribute("width", String(w));
      svg.setAttribute("height", String(h));
      svg.style.maxWidth = "none";
      svg.style.backgroundColor = "transparent";
      const markup = new XMLSerializer().serializeToString(svg);
      scale = Math.max(1, Math.min(scale, Math.sqrt(16000000 / (w * h))));
      const png = await rasterize(markup, w, h, scale);
      return { ok: true, width: w, height: h, scale: scale, png: png };
    } catch (e) {
      const message = (e && (e.message || e.str)) ? String(e.message || e.str) : String(e);
      return { ok: false, message: message };
    } finally {
      cleanup(id);
    }
  };

  window.noteDuoRun = function (id, source, colors, maxWidth, scale) {
    window.noteDuoRenderMermaid(source, colors, maxWidth, scale).then(function (result) {
      result.id = id;
      NoteDuo.postMessage(JSON.stringify(result));
    });
  };

  window.noteDuoMermaidReady = (typeof mermaid !== "undefined");
})();
