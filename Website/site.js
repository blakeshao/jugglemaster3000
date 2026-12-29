const preview = document.querySelector('#preview');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const video = preview.querySelector('video');

function play() {
  video.play().catch(() => {
    // Some browsers require a tap before playing muted video.
    preview.setAttribute('aria-label', 'Play kendama preview');
  });
}

video.onplaying = () => preview.setAttribute('aria-label', 'Pause kendama preview');
video.onpause = () => preview.setAttribute('aria-label', 'Play kendama preview');
preview.onclick = () => video.paused ? play() : video.pause();
reducedMotion.onchange = () => { if (reducedMotion.matches) video.pause(); };
if (!reducedMotion.matches) play();

const copy = document.querySelector('#copy');
const command = document.querySelector('#command');
const statusMessage = document.querySelector('[role="status"]');
let timeout;

copy.onclick = async () => {
  try {
    await navigator.clipboard.writeText(command.textContent);
    copy.classList.add('copied');
    statusMessage.textContent = 'Copied!';
  } catch {
    copy.classList.remove('copied');
    const selection = getSelection();
    selection.selectAllChildren(command);
    statusMessage.textContent = 'Command selected. Copy manually.';
  }
  clearTimeout(timeout);
  timeout = setTimeout(() => {
    copy.classList.remove('copied');
    statusMessage.textContent = '';
  }, 2200);
};
