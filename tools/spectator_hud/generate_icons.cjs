// Run with the installed sharp module directory as the first argument.
const sharp = require(process.argv[2] || 'sharp');
const fs = require('fs');
const path = require('path');
const source = 'luaui/images';
const target = 'luaui/images/scouter';
const glyphs = {
  income: 'M23 28V17M19 21L23 17L27 21',
  total: 'M28 17H19L24 22L19 27H28',
  damage: 'M23 17V27M18 22H28',
};
const icons = [
  ['metalIncome', 'groupicons/metal.png', 'income'],
  ['energyIncome', 'groupicons/energy.png', 'income'],
  ['metalProduced', 'groupicons/metal.png', 'total'],
  ['energyProduced', 'groupicons/energy.png', 'total'],
  ['armyValue', 'groupicons/weapon.png'],
  ['buildPower', 'groupicons/builder.png'],
  ['damageDealt', 'groupicons/weaponexplo.png', 'damage'],
];
async function main() {
  fs.mkdirSync(target, { recursive: true });
  for (const [key, file, badge] of icons) {
    const base = sharp(path.join(source, file)).resize(32, 32);
    if (badge) {
      const svg = `<svg width="32" height="32"><rect x="15" y="13" width="17" height="19" rx="3" fill="#182026" stroke="#c1c7c9"/><path d="${glyphs[badge]}" stroke="#fff2c1" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
      base.composite([{ input: Buffer.from(svg) }]);
    }
    await base.png().toFile(path.join(target, key + '.png'));
  }
  await sharp(Buffer.from('<svg width="32" height="32"><rect x="2" y="2" width="28" height="28" rx="3" fill="#182026" stroke="#c1c7c9" stroke-width="2"/><path d="M12 3V29M21 3V29M3 12H29M3 21H29" stroke="#737d83"/><path d="M4 4H11V11H4ZM13 4H20V11H13ZM4 13H11V20H4Z" fill="#a7d5aa"/><path d="M22 22H28V28H22Z" fill="#e5ad8a"/></svg>')).png().toFile(path.join(target, 'mapControl.png'));
}
main().catch(error => { console.error(error); process.exitCode = 1; });
