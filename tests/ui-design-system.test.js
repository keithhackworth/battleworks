const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');

const source = path => readFileSync(`src/client/UI/${path}.luau`, 'utf8');

test('new UI styling and raw controls do not exceed the legacy baseline', async () => {
  const { uiViolations } = await import('../scripts/ui-compliance.mjs');
  assert.deepEqual(uiViolations(), []);
});

const colors = body => Object.fromEntries(
  Array.from(body.matchAll(/(\w+)="([0-9A-F]{6})"/g), ([, key, hex]) => [
    key, [0, 2, 4].map(offset => parseInt(hex.slice(offset, offset + 2), 16) / 255),
  ]),
);
const luminance = rgb => rgb.map(value =>
  value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4,
).reduce((sum, value, index) => sum + value * [0.2126, 0.7152, 0.0722][index], 0);
function contrast(first, second) {
  const values = [luminance(first), luminance(second)].sort((a, b) => a - b);
  return (values[1] + .05) / (values[0] + .05);
}

test('both theme palettes meet contrast targets for production controls', () => {
  const theme = source('Theme');
  const style = source('InteractionStyle');
  const semantic = colors(theme.match(/Theme.semantic = palette\(\{([\s\S]*?)\}\)/)[1]);
  const roles = Array.from(style.matchAll(/(\w+)=\{"(\w+)","(\w+)"\}/g));
  assert.equal(roles.length, 7);
  const [, hover, pressed] = style.match(/Hover=([.\d]+),Pressed=([.\d]+)/).map(Number);
  for (const name of ['Engineering', 'Military']) {
    const palette = { ...semantic, ...colors(theme.match(new RegExp(`${name} = palette\\(\\{([\\s\\S]*?)\\}\\)`))[1]) };
    const check = (label, fill, ink, minimum) =>
      assert.ok(contrast(fill, ink) >= minimum, `${name} ${label}: ${contrast(fill, ink).toFixed(2)} < ${minimum}`);
    for (const [, variant, fillKey, labelKey] of roles) {
      const fill = palette[fillKey];
      const ink = palette[labelKey];
      check(variant, fill, ink, 4.5);
      check(`${variant} hover`, fill.map(value => value + (1 - value) * hover), ink, 4.5);
      check(`${variant} pressed`, fill.map(value => value * (1 - pressed)), ink, 4.5);
    }
    for (const surface of ['Window', 'Panel', 'Card', 'Input']) {
      check(`${surface} body`, palette[surface], palette.TextPrimary, 4.5);
      check(`${surface} secondary`, palette[surface], palette.TextSecondary, 4.5);
      check(`${surface} boundary`, palette[surface], palette.ControlBorder, 3);
      check(`${surface} focus`, palette[surface], palette.Focus, 3);
    }
  }
});

test('gallery entry uses Studio, server developer permission, and scoped Home checks', () => {
  const gallery = source('DesignGallery');
  assert.match(gallery, /if not Run:IsStudio\(\) then return end/);
  assert.match(gallery, /pcall\(Request,network,"ArenaPermissions"\)/);
  assert.match(gallery, /response\.developer~=true or not eligible\(\)/);
  assert.match(gallery, /context\.router:current\(\)=="home"/);
  assert.match(gallery, /context\.scope:add\(function\(\) if close then close\(\) end end\)/);
});

test('gallery opens above the routed Home shell and reports failed startup', () => {
  const gallery = source('DesignGallery');
  assert.match(gallery, /context\.content:FindFirstAncestorWhichIsA\("ScreenGui"\)/);
  assert.match(gallery, /DisplayOrder=host\.DisplayOrder\+1/);
  assert.doesNotMatch(gallery, /DisplayOrder=90/);
  assert.match(gallery, /pcall\(open,gui/);
  assert.match(gallery, /if not opened then\s+gui:Destroy\(\)/);
  assert.match(gallery, /Controls\.status\(context\.content,"Danger"/);
  assert.ok(gallery.indexOf('close=result') < gallery.indexOf('gui.Parent=playerGui'));
});

test('the gallery exercises opt-in persistent navigation using the production shell', () => {
  const gallery = source('DesignGallery');
  const shell = source('Layouts/Standard');
  for (const scenario of [
    'Expanded page', 'Retracted gameplay', 'Retracted workspace',
    'Gameplay overlay', 'Compact', 'Modal over navigation',
  ]) assert.ok(gallery.includes(`"${scenario}"`));
  assert.match(gallery, /Standard\.new\(stage,\{theme=Theme,assets=assets,items=Routes\.items/);
  assert.match(gallery, /persistentNavigation=true,surface=surface,presentation=initial/);
  assert.match(gallery, /experience:setNavigationLocked\(true\)/);
  const persistent = shell.slice(shell.indexOf('local function update()'), shell.indexOf('header.root.Visible = not fullWidth()'));
  assert.match(persistent, /menu:setRetracted\(not expanded/);
  assert.doesNotMatch(persistent, /onGameplayView|onSelect/);
  assert.match(shell, /local overlay=surface=="gameplay" or width<620/);
  assert.match(shell, /if navigationLocked then return end/);
});

test('routed production shell separates case presentation from activity departure', () => {
  const app = source('App');
  const router = source('Router');
  assert.match(app, /persistentNavigation=not page\.editor/);
  assert.match(app, /BattleWorksCaseActive/);
  const presentation = app.slice(app.indexOf('onPresentation=function'), app.indexOf('onClose = options.onClose'));
  assert.match(presentation, /onGameplayView/);
  assert.doesNotMatch(presentation, /Grounds\.leave|router:navigate/);
  assert.match(app, /activeContext\.confirmNavigation\(navigate\)/);
  assert.match(app, /title="Leave activity\?"/);
  assert.match(app, /WorldEditorAccess\)\.confirmExit/);
  assert.match(router, /Style\.setTheme\(content,page\.uiTheme/);
});

test('the fallback screen manager shares the same case and guards departures', () => {
  const legacy = source('LegacyCase');
  assert.match(legacy, /Standard\.new\(gui,\{persistentNavigation=true/);
  assert.match(legacy, /shell\.exitBattle\(\)/);
  assert.match(legacy, /confirmLeave\(function\(\)switch\(item\.id\)end\)/);
  assert.match(legacy, /applyPendingConfiguration\(\)/);
  assert.match(legacy, /BattleWorksRoutedShellOpen/);
});
