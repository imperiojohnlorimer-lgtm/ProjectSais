/* SAIS: draws a PDF's pages as pictures in the preview, with Mozilla's
 * pdf.js (pdfjs-dist 6.5.438, legacy build, Apache-2.0, LICENSE-pdfjs.txt),
 * kept here so it works offline and on phones, whose browsers often show a
 * PDF in a frame as a blank box. Loaded by lib/utils/web_document_view_web.dart.
 *
 * window.saisRenderPdf(bytes, container) -> Promise: fills [container] with
 * one canvas per page, as wide as the container, at most MAX_PAGES pages
 * (then a note to download the file for the rest), drawn at no more than
 * twice the screen's pixels, so a long file can't use up a phone's memory.
 * Rejects when pdf.js can't
 * be loaded or can't read the file; the app then falls back to the
 * browser's own viewer.
 */
(function () {
  'use strict';
  const base = new URL('vendor/pdfjs/', document.baseURI).href;
  let library = null;
  const MAX_PAGES = 20;
  const MAX_RATIO = 2;

  function load() {
    if (!library) {
      library = import(base + 'pdf-6.5.438.min.js')
        .then((pdfjs) => {
          pdfjs.GlobalWorkerOptions.workerSrc = base + 'pdf-6.5.438.worker.min.js';
          return pdfjs;
        })
        .catch((error) => {
          library = null;
          throw error;
        });
    }
    return library;
  }

  // The container's width once it is on the page (it can start at 0).
  function widthOf(container) {
    return new Promise((resolve) => {
      let tries = 0;
      const check = () => {
        const width = container.clientWidth;
        if (width > 0 || tries++ > 60) resolve(width || 800);
        else requestAnimationFrame(check);
      };
      check();
    });
  }

  window.saisRenderPdf = async function (bytes, container) {
    const pdfjs = await load();
    // pdf.js takes the bytes over; it gets its own copy.
    const task = pdfjs.getDocument({
      data: bytes.slice(),
      isEvalSupported: false,
      enableXfa: false,
    });
    const pdf = await task.promise;
    const width = Math.max(200, (await widthOf(container)) - 24);
    const ratio = Math.min(window.devicePixelRatio || 1, MAX_RATIO);
    container.replaceChildren();
    const shown = Math.min(pdf.numPages, MAX_PAGES);
    for (let number = 1; number <= shown; number++) {
      const page = await pdf.getPage(number);
      const natural = page.getViewport({ scale: 1 });
      const scale = Math.min(width / natural.width, 2);
      const viewport = page.getViewport({ scale: scale * ratio });
      const canvas = document.createElement('canvas');
      canvas.width = Math.floor(viewport.width);
      canvas.height = Math.floor(viewport.height);
      canvas.style.width = Math.floor(viewport.width / ratio) + 'px';
      canvas.style.height = Math.floor(viewport.height / ratio) + 'px';
      canvas.style.display = 'block';
      canvas.style.margin = '12px auto';
      canvas.style.background = '#fff';
      canvas.style.boxShadow = '0 1px 4px rgba(15, 23, 42, 0.25)';
      canvas.setAttribute('role', 'img');
      canvas.setAttribute('aria-label', 'Page ' + number + ' of ' + pdf.numPages);
      container.appendChild(canvas);
      await page.render({ canvas, canvasContext: canvas.getContext('2d'), viewport })
        .promise;
      page.cleanup();
    }
    if (pdf.numPages > shown) {
      const note = document.createElement('p');
      note.textContent = 'Showing the first ' + shown + ' of ' + pdf.numPages +
        ' pages. Download the file to see the rest.';
      note.style.cssText = 'margin:16px auto 24px;max-width:' + width +
        'px;text-align:center;font:14px/1.4 Inter,Roboto,Arial,sans-serif;' +
        'color:#475569;';
      container.appendChild(note);
    }
    await pdf.destroy();
  };
})();
