from pathlib import Path
from playwright.sync_api import sync_playwright
import subprocess,os,time,urllib.request
ROOT = Path(__file__).resolve().parents[1]
results=[]; errors=[]
def ck(label,value):
    results.append((label,bool(value))); print(('PASS' if value else 'FAIL'),label,flush=True)
try:
    with sync_playwright() as p:
        b=p.chromium.launch(headless=True,executable_path=os.environ.get('CHROMIUM_PATH') or None,args=['--no-sandbox','--disable-dev-shm-usage'])
        page=b.new_page(viewport={'width':1440,'height':900},timezone_id='America/New_York'); page.on('pageerror',lambda err:errors.append(str(err)))
        page.set_content('<!DOCTYPE html><html lang="en"><head><meta name="viewport" content="width=device-width, initial-scale=1"></head><body><div id="app"></div></body></html>');page.add_style_tag(content=(ROOT/'styles.css').read_text())
        page.evaluate("""() => {window.__RTG_DEV_MODE__=true;const make=()=>{const m=new Map();return {getItem:k=>m.has(k)?m.get(k):null,setItem:(k,v)=>m.set(k,v),removeItem:k=>m.delete(k)}};Object.defineProperty(window,'sessionStorage',{value:make()});Object.defineProperty(window,'localStorage',{value:make()});history.pushState=(s,t,u)=>{location.hash=u};history.replaceState=(s,t,u)=>{location.hash=u};}""")
        page.add_script_tag(content=(ROOT/'web/react.production.min.js').read_text());page.add_script_tag(content=(ROOT/'web/react-dom.production.min.js').read_text());page.add_script_tag(content='React.Fragment = function RTGFragment(props){return props.children;}');page.add_script_tag(content=(ROOT/'dist/app.js').read_text())
        page.get_by_role('button',name='University of San Carlos',exact=False).click()
        page.evaluate("""(()=>{const base=blankEditor();Object.assign(base,{details:'Fictional test',campusIds:['usc-talamban'],levels:['College'],arrangement:'full_suspension',effectiveFrom:phtAt(0,0),classEffectiveFrom:phtAt(0,0),effectiveUntil:phtAt(1,0),classEffectiveUntil:phtAt(1,0),publishedAt:phtAt(0,0),version:1});db.announcements=[{...base,id:'active',title:'Active fixture',lifecycle:'published'},{...base,id:'future',title:'Future fixture',lifecycle:'published',effectiveFrom:phtAt(1,0),classEffectiveFrom:phtAt(1,0),effectiveUntil:phtAt(2,0),classEffectiveUntil:phtAt(2,0)},{...base,id:'pending',title:'Pending fixture',lifecycle:'scheduled',publishedAt:'',publishAt:phtAt(1,8)},{...base,id:'draft',title:'Draft fixture',lifecycle:'draft'},{...base,id:'past',title:'Past fixture',lifecycle:'published',effectiveFrom:phtAt(-2,0),effectiveUntil:phtAt(-1,0),classEffectiveFrom:phtAt(-2,0),classEffectiveUntil:phtAt(-1,0)},{...base,id:'cancelled',title:'Cancelled fixture',lifecycle:'cancelled'}];persist();go('announcements',true)})()""")
        page.set_default_timeout(3500)
        for title in ['Active','Future','Pending','Draft','Past','Cancelled']:
            row=page.locator('tbody tr').filter(has_text=title+' fixture');row.get_by_role('button',name='View',exact=True).click()
            d=page.get_by_role('dialog');ck(title+' read-only detail',d.locator('button').count()==1 and d.get_by_role('button',name='Close dialog').count()==1 and title+' fixture' in d.inner_text());
            page.keyboard.press('Escape');ck(title+' Escape closes',d.count()==0)
        page.evaluate("db.events=[...NOTICE_TYPES.map((type,i)=>({id:'audit'+i,at:phtAt(0,8,i),actor:'Maria Santos',action:'Posted',record:type+' fixture',recordId:'active',announcementType:type,noticeVersion:1})),{id:'legacy',at:phtAt(0,7),actor:'Maria Santos',action:'Added campus',record:'Campus',recordId:'campus'}];persist();go('audit-log',true)")
        ck('audit five columns',page.locator('thead th').all_text_contents()==['Date and time (PHT)','Admin','Action','Type','Record'])
        ck('all types plus dash',set(page.locator('tbody tr td:nth-child(4)').all_text_contents())=={'Class suspension','Partial class suspension','Resumption','Emergency','Weather advisory','General notice','—'})
        page.get_by_role('button',name='Resumption fixture',exact=True).click();ck('audit captured type', 'Resumption' in page.get_by_role('dialog').inner_text());page.get_by_role('button',name='View record').click();ck('audit link read-only',page.get_by_role('dialog').locator('.dialog-actions').count()==0);page.keyboard.press('Escape')
        page.set_viewport_size({'width':390,'height':844});ck('audit narrow no page overflow',page.evaluate('document.documentElement.scrollWidth<=innerWidth'))
        page.set_viewport_size({'width':1280,'height':900});page.evaluate("activateDevelopmentSession('cebu-city-lgu');go('audit-log',true)");ck('LGU audit same headers',page.locator('thead th').all_text_contents()==['Date and time (PHT)','Admin','Action','Type','Record'])
        page.evaluate("activateDevelopmentSession('system');initOrgForm();Object.assign(ui,{orgName:'New school',orgShortName:'New school',orgOwner:'Owner',orgEmail:'owner@new.example',orgSector:'private'});go('create-account',true)");page.wait_for_timeout(100);page.evaluate('reviewOrganization()')
        d=page.get_by_role('dialog');ck('school provision review concise',d.locator('.note-box').count()==0 and d.get_by_role('button',name='Create organization',exact=True).count()==1 and d.get_by_role('button',name='Keep editing').count()==1);d.get_by_role('button',name='Create organization',exact=True).click()
        ck('new org active',page.locator('tbody tr').filter(has_text='New school').locator('.status-text').inner_text()=='Active');ck('no system recent activity',page.get_by_text('Recent activity',exact=True).count()==0 and page.evaluate('platform.events.length>0'))
        page.locator('tbody tr').filter(has_text='New school').get_by_role('button',name='View').click();page.get_by_role('button',name='Suspend',exact=True).click();page.get_by_role('dialog').get_by_role('button',name='Suspend',exact=True).click();ck('suspended display',page.locator('tbody tr').filter(has_text='New school').locator('.status-text').inner_text()=='Suspended')
        page.get_by_role('button',name='Reactivate',exact=True).click();page.get_by_role('dialog').get_by_role('button',name='Reactivate',exact=True).click();ck('reactivation preserves unverified',page.evaluate("platform.organizations.find(o=>o.name==='New school').verified===false"));ck('only account states',set(page.locator('tbody .status-text').all_text_contents())<={'Active','Suspended'})
        page.locator('tbody tr').filter(has_text='New school').get_by_role('button',name='Edit',exact=True).click();page.wait_for_timeout(100);page.evaluate('reviewOrganization()');ck('edit save changes',page.get_by_role('dialog').get_by_role('button',name='Save changes',exact=True).count()==1);page.keyboard.press('Escape')
        page.evaluate("initOrgForm();Object.assign(ui,{orgName:'Mandaue Government',orgShortName:'Mandaue City',orgOwner:'City Owner',orgEmail:'owner@city.example',orgType:'lgu',orgJurisdiction:'0731300000'});reviewOrganization()")
        ck('LGU provision review concise',page.get_by_role('dialog').locator('.note-box').count()==0 and page.get_by_role('dialog').get_by_role('button',name='Create organization').count()==1);page.get_by_role('dialog').get_by_role('button',name='Create organization').click();ck('LGU created active',page.locator('tbody tr').filter(has_text='Mandaue Government').locator('.status-text').inner_text()=='Active')
        ck('no page errors',not errors);print('Page errors:',errors);b.close()
finally:
    print('RESULT',sum(v for _,v in results),'/',len(results),flush=True)
if not all(v for _,v in results): raise SystemExit(1)
