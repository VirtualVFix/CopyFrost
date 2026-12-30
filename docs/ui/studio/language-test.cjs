// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,d,f,assert})=>{
 const root=()=>get('.approved-surface').shadowRoot;
 const popup=()=>get('.settings-body [data-change=language]');
 const restart=()=>get('.settings-body [data-do=restart-language]');
 const title=()=>restart().closest('.form-row').textContent.trim();
 const pick=name=>{popup().value=name;popup().dispatchEvent(new f.Event('change',{bubbles:true}))};
 const part=value=>get(`[data-do=setting-part][data-v=${value}]`).click();

 // General opens with the popup in its first row. It names every language by itself.
 show('settings');
 const rows=()=>[...popup().closest('.form-box').querySelectorAll('.form-row')].map(row=>row.textContent.trim());
 assert.equal(popup().closest('.field-group').querySelector('h3').textContent,'Get started');
 assert.equal(popup().closest('.field-group'),get('.settings-body .field-group'));
 assert.ok(rows()[0].startsWith('Language'));
 assert.ok(rows()[1].startsWith('Set up CopyFrost'));
 assert.deepEqual([...popup().options].map(o=>o.textContent),['Same as macOS','Deutsch','English','Español','Français','Italiano',
  'Nederlands','Português (Brasil)','Русский','한국어','日本語','简体中文','繁體中文']);
 assert.equal(popup().value,'Same as macOS');assert.equal(popup().getAttribute('aria-label'),'Language');

 // The language of macOS under its own name changes nothing, so nothing asks for a restart.
 assert.equal(restart(),null);
 pick('English');assert.equal(restart(),null);

 // Another language waits for a restart. The choice stays while the person looks around.
 pick('Deutsch');assert.equal(title(),'Restart CopyFrost to use DeutschRestart Now');
 assert.equal(rows()[1],title());
 part('startup');
 assert.equal(popup(),null);assert.ok(!root().textContent.includes('Language'));
 part('setup');
 assert.equal(popup().value,'Deutsch');assert.ok(restart());
 pick('Same as macOS');assert.equal(restart(),null);

 // After the restart the choice is in use, and the way back needs a restart too.
 pick('日本語');restart().click();
 assert.equal(restart(),null);assert.equal(popup().value,'日本語');
 pick('Same as macOS');assert.equal(title(),'Restart CopyFrost to use EnglishRestart Now');
 pick('日本語');

 // Reset leaves it alone, as it does with the login item.
 part('reset');root().querySelector('[data-do=reset-settings]').click();
 root().querySelector('[data-do=apply-reset]').click();
 part('setup');assert.equal(popup().value,'日本語');assert.equal(restart(),null);

 // The example opens with the row that asks for the restart, and search leads to the popup.
 show('feature-language');
 assert.equal(popup().value,'Deutsch');assert.ok(restart());
 assert.equal(get('.settings-body h1').textContent,'General');
 show('settings');
 const box=get('[data-bind=settings-search]');
 for(const word of ['language','japanese','locale','日本語']){
  box.value=word;box.dispatchEvent(new f.Event('input',{bubbles:true}));
  assert.ok([...d.querySelectorAll('.setting-hit b')].some(el=>el.textContent==='Language'),word)
 }
 show('preferences-settings-startup');
 const field=get('[data-bind=settings-search]');
 field.value='japanese';field.dispatchEvent(new f.Event('input',{bubbles:true}));
 [...d.querySelectorAll('.setting-hit')].find(el=>el.querySelector('b').textContent==='Language').click();
 assert.ok(popup());
 show('settings')

 // Setup opens in the language of the Mac, like the app. It has no choice of its own, on no step.
 for(let step=0;step<7;step++){
  show('setup-'+step);
  assert.ok(get('.wizard .step-count').textContent.startsWith('Step '+(step+1)+' of 7'));
  assert.equal(get('.setup-language,[data-change=setup-language],[aria-label="Language for setup"]'),null);
 }
};
