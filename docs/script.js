'use strict';
const sliders = document.querySelectorAll('.mini-mixer input[type=range]');
function updateSlider(slider) {
  const output = document.querySelector('output[for="'+slider.id+'"]');
  output.value = slider.value+'%';
  slider.setAttribute('aria-valuetext', slider.value+'%');
}
sliders.forEach(slider => {updateSlider(slider);slider.addEventListener('input', () => updateSlider(slider));});
document.getElementById('reset-demo').addEventListener('click', () => {
  sliders.forEach(slider => { slider.value = slider.defaultValue; updateSlider(slider); });
});
