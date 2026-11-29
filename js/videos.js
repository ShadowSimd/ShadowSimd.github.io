// Loads a YouTube player only when its thumbnail is tapped, so the page stays light.
document.querySelectorAll('.player[data-id]').forEach(function (button) {
  button.addEventListener('click', function () {
    var frame = document.createElement('iframe');
    frame.src = 'https://www.youtube-nocookie.com/embed/' + button.dataset.id + '?autoplay=1&rel=0&playsinline=1';
    frame.title = button.getAttribute('aria-label') || 'Planet Builder Idle video';
    frame.allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen';
    frame.allowFullscreen = true;
    button.replaceWith(frame);
    frame.className = 'player';
  });
});
