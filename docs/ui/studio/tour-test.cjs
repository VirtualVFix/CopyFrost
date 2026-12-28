// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,d,f,assert})=>{
 const choose=(action,v)=>get('[data-do='+action+'][data-v="'+v+'"]').click();
 const tiles=()=>[...d.querySelectorAll('.story-cards .activity-tile')].map(el=>el.dataset.v);
 const chips=()=>[...d.querySelectorAll('.story-image .chip')].map(el=>el.textContent);
 // Five slides. The first two choose filters and transforms by activity, so there is no third one for activities.
 const slides=()=>[...d.querySelectorAll('.story .page-dot')].map(el=>el.getAttribute('aria-label')||el.title);
 show('updates');
 assert.equal(get('.story h1').textContent,'Favorite filters');
 assert.deepEqual(slides(),['Favorite filters','Favorite transforms','Save any record to a file','Choose your view','CopyFrost in Light and Dark']);
 assert.equal(get('.step-count').textContent,'1 of 5');
 assert.ok(get('.pager [aria-label="Previous slide"]').disabled);
 assert.equal(get('.story-heading p').textContent,'Choose filters based on your activity. The ones that suit it appear above History.');
 get('.pager [aria-label="Next slide"]').click();
 assert.equal(get('.story h1').textContent,'Favorite transforms');assert.equal(get('.step-count').textContent,'2 of 5');
 assert.equal(get('.story-heading p').textContent,'Choose transforms based on your activity. The ones that suit it appear at the top of the Transform menu.');
 show('slide-5');
 assert.equal(get('.step-count').textContent,'5 of 5');assert.ok(get('.pager [aria-label="Next slide"]').disabled);
 assert.ok(get('.window-foot [data-do=end-news]'));
 // A second activity replaces the first. Several at once are for Setup.
 show('slide-1');choose('story-choice','code');choose('story-choice','writing');
 assert.deepEqual([...d.querySelectorAll('.story-cards [aria-pressed=true]')].map(el=>el.dataset.v),['writing']);
 // Filters and transforms offer the same sets, never a single filter or transform.
 show('slide-2');const sets=tiles();
 assert.equal(sets.length,9);
 show('slide-1');
 assert.deepEqual(tiles(),sets);
 assert.equal(get('.story h1').textContent,'Favorite filters');
 assert.ok(get('.story-label [data-v=basic][aria-pressed=true]'));
 assert.match(get('.activity-summary').textContent,/^Basic12 pinned/);
 // The preview shows the chosen set. Nothing is saved before Use these pins.
 const basic=chips();
 choose('story-choice','code');
 assert.ok(get('.activity-tile[data-v=code][aria-pressed=true]'));
 assert.notDeepEqual(chips(),basic);
 const apply=()=>get('[data-do=apply-slide]');
 assert.equal(apply().textContent,'Use these pins');
 choose('slide','2');choose('slide','1');
 assert.ok(get('[data-v=basic][aria-pressed=true]'));
 choose('story-choice','code');apply().click();
 assert.equal(apply().textContent,'Applied');assert.ok(apply().disabled);
 // Only the filters change.
 choose('slide','2');assert.ok(get('.story-label [data-v=basic][aria-pressed=true]'));
 show('slide-1');
 choose('story-choice','custom-filters');
 assert.ok(get('[data-v=custom-filters][aria-pressed=true]'));
 // A slide links only to a place the app can open. The notes and their version stand in the footer.
 const links=[1,2,3,4,5].map(i=>{show('slide-'+i);return get('.story-apply .link')?.textContent??''});
 assert.deepEqual(links,['Build a filter…','Edit pins…','','Open History','']);
 assert.equal(get('.window-foot .news-notes summary').textContent,'Release notes');
 assert.match(get('.window-foot').textContent,/Show after updates.*Version 1\.0/s);
 // Setup: the choices for Quick strip share a line.
 show('setup-strip');
 const row=get('.wizard .strip-choices');
 assert.equal(f.getComputedStyle(row).gridTemplateColumns,'1fr 1fr');
 assert.deepEqual([...row.querySelectorAll('[data-do=wiz-toggle]')].map(el=>el.dataset.v),['icons','stripPaste','stripPeek']);
 show('setup-3');assert.equal(get('.wizard .strip-choices'),null);
 // Every Setup scene draws the window at one size.
 const rules=[...d.styleSheets].flatMap(sheet=>[...sheet.cssRules]).flatMap(rule=>rule.media?[...rule.cssRules]:[rule]);
 const sizes=rules.filter(rule=>rule.selectorText==='#desktop[data-cf-view^=cf-setup] #stage>.wizard');
 assert.deepEqual(sizes.map(rule=>[rule.style.width,rule.style.height]),[['min(894px,100%)','691px']]);
 // Both icons on the last slide use the artwork class that has the round corners.
 show('slide-5');
 assert.equal(d.querySelectorAll('.art-sample .brand-art[data-img$=-app-icon]').length,2)
};
