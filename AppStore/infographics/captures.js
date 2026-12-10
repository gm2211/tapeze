// Which raw capture (AppStore/Screenshots/raw-v3) each slide uses, and pixel positions inside it.
// Boxes are [x, y, w, h]; points are [x, y], all in raw px of a 1320x2868 capture.
const KB = [48, 1866, 1224, 882];            // keyboard only
const KB_FIELD = [48, 1730, 1224, 1018];     // keyboard plus the text field above it
module.exports = {
  hero: { file: '01-messages-light.png', kb: KB_FIELD, o: [682, 2200], p: [745, 2138] },
  trail: { file: '02-trail.png', kb: KB, loop: [444, 2414] },
  dictation: null,                            // needs the keyboard inside a host app; see README
  tools: {
    file: '01-messages-light.png', kb: [48, 1866, 560, 882], sheet: '04-tool-column.png',
    items: [['Undo', [186, 2065]], ['Redo', [186, 2280]], ['Paste', [186, 2510]], ['Copy', [186, 2700]]],
  },
  trackpad: { file: '01-messages-light.png', kb: KB_FIELD, space: [682, 2640] },
  themes: ['01-messages-light.png', '06-dark-ember.png', '07-graphite.png'],
  fonts: '08-fonts.png',
  layout: { file: '09-layout-editor.png', from: [270, 1590], to: [1046, 1590] },
  split: { file: '10-split-landscape.png', kb: [234, 215, 2400, 1030], left: [589, 695], right: [2036, 695], tools: [1434, 774] },
  numbers: { file: '05-numbers.png', kb: KB_FIELD },
};
