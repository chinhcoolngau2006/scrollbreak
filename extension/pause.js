// Pauses videos while the page is hidden and resumes them when it is visible again.
function scrollbreakAttach(doc) {
  let toResume = [];

  doc.addEventListener('visibilitychange', () => {
    if (doc.hidden) {
      toResume = [...doc.querySelectorAll('video')].filter((v) => !v.paused);
      toResume.forEach((v) => v.pause());
      return;
    }
    const videos = toResume.filter((v) => v.isConnected);
    toResume = [];
    videos.forEach((v) => v.play().catch(() => {}));
  });

  // Media events do not bubble, so listen in the capture phase.
  doc.addEventListener('play', (event) => {
    if (!doc.hidden) return;
    event.target.pause();
    // The site moved on to this video. Resume only this one, so two never play together.
    toResume = [event.target];
  }, true);
}

if (typeof chrome !== 'undefined' && chrome.runtime && chrome.runtime.id) {
  scrollbreakAttach(document);
}
