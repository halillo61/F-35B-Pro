#!/usr/bin/env python3
"""Writes the clickable controls into Models/Cockpit.xml and Models/Instruments/PCD/pcd_3d.xml.

Movement (pivot, axis) comes from model.py through $CK_WORK/ani.pkl, clicks and tooltips from the table below.
Only the text between the 'generated controls' markers and the effect list of the new objects is replaced."""
import pickle,re
from xml.sax.saxutils import escape
from ckpath import WORK,REPO
ANI,RIDE=pickle.load(open(WORK+'ani.pkl','rb'))
L,M,UP,DN=0,1,3,4                    # mouse: left, middle, wheel up, wheel down
def step(fn): return {L:fn%'1',UP:fn%'1',M:fn%'-1',DN:fn%'-1'}
def stepv(fn,d): return {L:fn%('%g'%d),UP:fn%('%g'%d),M:fn%('%g'%-d),DN:fn%('%g'%-d)}
PM=' (click / wheel: +, middle click: -)'
NS=''
P={ # object: (tooltip, action)      action = Nasal text for a left click, or {button: Nasal}
 'sw_left_stovl':('STOVL + Auto-Hover / CTOL (f)','f35.CKPT.press("sw_left_stovl"); f35.toggle_stovl();'),
 'sw_left_hover':('Land Here / Back to Hover (d)','f35.CKPT.press("sw_left_hover"); f35.toggle_land_here();'),
 'sw_jettison':('Jettison: Fuel Dump to Hover Weight (Ctrl+F)','f35.CKPT.press("sw_jettison"); f35.toggle_fuel_dump();'),
 'sw_alt_gear':('Alternate Gear Extension','f35.CKPT.alt_gear();'),
 'sw_ldg_lights':('Landing / Taxi Lights','f35.CKPT.landing_lights();'),
 'sw_park_brake':('Parking Brake (Shift+B)','f35.CKPT.parking_brake();'),
 'sw_auto_recovery':('Auto Recovery / Hover Level','f35.CKPT.press("sw_auto_recovery"); f35.toggle_hover();'),
 'sw_right_batt':('Battery Master ON/OFF','setprop("/controls/electric/battery-switch", !(getprop("/controls/electric/battery-switch") or 0));'),
 'sw_right_aux_334':('IPP (APU) ON/OFF','f35.toggle_ipp();'),
 'sw_right_aux_374':('Auto GCAS ON/OFF: automatic recovery from a dive into the ground','f35.AGCAS.toggle();'),
 'ufcp_knob_0':('HMD Brightness'+PM,stepv('f35.CKPT.hmd_brt(%s);',.1)),
 'ufcp_knob_1':('HMD: Off / Night / Auto / Day'+PM,step('f35.CKPT.hmd_knob(%s);')),
 'ufcp_knob_2':('HMD Video: EO-DAS Look-Through (Shift+L)','f35.CKPT.press("ufcp_knob_2"); f35.EODAS.toggle();'),
 'ufcp_knob_3':('HMD Video: Canopy Clear / Tint / Night Vision (Shift+C)','f35.CKPT.press("ufcp_knob_3"); f35.HMDS.toggle_canopy_mode();'),
 'ufcp_knob_4':('PCD: Off / Night / Auto / Day'+PM,step('f35.CKPT.mfd_knob(%s);')),
 'ufcp_knob_5':('PCD Brightness'+PM,stepv('f35.CKPT.mfd_brt(%s);',.1)),
 'sw_master_arm':('Master Arm (m)','f35.SMS.toggle_arm();'),
 'kn_vol_a':('Radio A (COM1) Volume'+PM,stepv('f35.CKPT.volume("/instrumentation/comm/volume", %s, "RADIO A");',.05)),
 'kn_vol_b':('Radio B (COM2) Volume'+PM,stepv('f35.CKPT.volume("/instrumentation/comm[1]/volume", %s, "RADIO B");',.05)),
 'kn_vol_c':('Overall Sound Volume'+PM,stepv('f35.CKPT.volume("/sim/sound/volume", %s, "SOUND");',.05)),
 'sw_pedal_adj':('Pedal Adjust'+PM,stepv('f35.CKPT.pedal_adj(%s);',.25)),
 'sfd_knob_1':('Standby Display Brightness','f35.CKPT.sfd_brt();'),
 'sfd_knob_2':('Standby Display Align'+NS,None),
 'sfd_knob_3':('Altimeter Setting'+PM,stepv('f35.CKPT.baro(%s);',.01)),
 'pedestal_vent':('Air Outlet'+NS,None),'pedestal_keys':('Maintenance Connector'+NS,None),
 'sw_rud_trim':('Rudder Trim: click = Left, middle click = Right, wheel',{L:'f35.CKPT.rudder_trim(-1);',M:'f35.CKPT.rudder_trim(1);',UP:'f35.CKPT.rudder_trim(-1);',DN:'f35.CKPT.rudder_trim(1);'}),
 'sw_fcs_reset':('FCS / Engine Reset: trims, FBW, Master Caution','f35.CKPT.fcs_reset();'),
 'sw_canopy':('Canopy Open / Close (c)','f35.canopy_switch(2);'),
 'sw_engine':('Engine RUN (s) / OFF','f35.CKPT.engine_switch();'),
 'sw_engine_guard':('Engine RUN (s) / OFF','f35.CKPT.engine_switch();'),
 'sw_vs_bit':('Vehicle Systems BIT'+NS,'f35.CKPT.press("sw_vs_bit");'),
 'defog_lever':('Canopy Defog'+NS,'f35.CKPT.defog();'),
 'deco_incep_thr':('Throttle Active / Passive'+NS,None),'deco_incep_stk':('Side Stick Active / Passive'+NS,None),
 'deco_bos':('Back-up Oxygen / Survival Kit'+NS,None),'deco_edtc':('Data Transfer Cartridge'+NS,None),
 'seat_safe_lever':('Ejection Seat SAFE / ARMED','f35.CKPT.seat_safe();'),
 'kn_int_lights':('Cockpit Lights: Auto / Off / Dim / Bright (Shift+K)'+PM,step('f35.CKPT.cockpit_lights(%s);')),
 'sw_hud_ir':('HUD Color: Green / Amber IR (Shift+R)','f35.EODAS.toggle_ir();'),
 'thr_range':('Radar and Map Range (< >)'+PM,{L:'f35.APG81.inc_range();',UP:'f35.APG81.inc_range();',M:'f35.APG81.dec_range();',DN:'f35.APG81.dec_range();'}),
 'thr_spdbrk':('Speedbrake (Ctrl+B)','f35.CKPT.speedbrake();'),
 'thr_radar':('Radar Mode (r)','f35.APG81.cycle_mode();'),
 'stk_pickle':('Weapon Release (e)','f35.fire_weapon();'),'stk_trigger':('Trigger: Fire Selected Weapon (e)','f35.fire_weapon();'),
 'stk_wpn':('Select Weapon (q)','f35.cycle_weapon();'),'stk_das':('Weapon Bay Doors (Ctrl+O)','f35.toggle_bay_doors();'),
}
 # the frame of the panoramic display and the shell round it; not the lower frame, a missed key would move the view
P['pcd_bezel_left']=P['pcd_bezel_right']=P['pcd_bezel_top']=P['glare_top']=('Close Look at the Display / Back (y)','f35.PCD_VIEW.toggle();')
IN_C={'defog_lever','deco_incep_thr','deco_incep_stk','deco_bos','deco_edtc','seat_safe_lever','kn_int_lights'}
def file_of(n): return ANI[n]['file'] if n in ANI else 'C' if n in IN_C or n.startswith(('thr_','stk_')) else 'P'
def n3(v): return ' '.join('<%s-m>%.5f</%s-m>'%(a,x,a) for a,x in zip('xyz',v))
def axis(v): return ''.join('<%s>%.5f</%s>'%(a,x,a) for a,x in zip('xyz',v))
def move(n,a):
    o=['<animation>','  <type>%s</type>'%a['kind'],'  <object-name>%s</object-name>'%n,'  <property>%s</property>'%a['prop'],'  <factor>%g</factor>'%a['factor']]
    if a['offset']: o.append('  <offset-%s>%g</offset-%s>'%(('deg',a['offset'],'deg') if a['kind']=='rotate' else ('m',a['offset'],'m')))
    if a['kind']=='rotate': o.append('  <center>%s</center>'%n3(a['center']))
    return o+['  <axis>%s</axis>'%axis(a['axis']),'</animation>']
def pick(n,label,act,base):
    o=['<animation>','  <type>pick</type>','  <object-name>%s</object-name>'%n]+(['  <object-name>%s_base</object-name>'%n] if base else [])+['  <visible>true</visible>']
    for b,s in ({} if act is None else act if isinstance(act,dict) else {L:act}).items():
        o+=['  <action>','    <button>%d</button>'%b,'    <repeatable>false</repeatable>','    <binding><command>nasal</command><script>%s</script></binding>'%escape(s),'  </action>']
    return o+['  <hovered>','    <binding><command>set-tooltip</command><tooltip-id>ck-%s</tooltip-id><label>%s</label></binding>'%(n.replace('_','-'),escape(label)),'  </hovered>','</animation>']
def effect(names): return ['<effect>','  <inherits-from>Aircraft/F-35B-Pro/Models/Effects/f35_das_tub</inherits-from>']+['  <object-name>%s</object-name>'%n for n in names]+['</effect>']
def ride(names,like):                # switches on a grip copy the animations of the grip
    out=[]
    for blk in re.findall(r'<animation>.*?</animation>',like,re.S):
        if '<type>pick' in blk: continue
        out+=re.sub(r'<object-name>.*?</object-name>','\n'.join('<object-name>%s</object-name>'%n for n in names),blk,count=1,flags=re.S).split('\n')
    return [l.strip() for l in out if l.strip()]
for k,rel,ind in (('C','Models/Cockpit.xml','\t'),('P','Models/Instruments/PCD/pcd_3d.xml','  ')):
    s=open(REPO+rel).read(); a,b=s.index('<!-- BEGIN generated controls -->'),s.index('<!-- END generated controls -->'); hand=s[:a]+s[b:]
    names=[n for n in {**P,**ANI} if file_of(n)==k]; ac=set(re.findall(r'^name "([^"]+)"',open(REPO+rel.replace('.xml','.ac')).read(),re.M))
    assert set(names)<=ac,(rel,'missing in the model',set(names)-ac)
    listed=set(re.findall(r'<object-name>([^<]+)',''.join(re.findall(r'<effect>.*?</effect>',hand,re.S)))); w=['','<!-- Written by tools/cockpit/genxml.py: change the table there, not here -->']
    extra=sorted(n for n in ac if n not in listed and n!='panel'); w+=effect(extra) if extra else []
    if k=='C':
        for g,ns in RIDE.items(): w+=ride(ns,''.join(x for x in re.findall(r'<animation>.*?</animation>',hand,re.S) if '<object-name>%s</object-name>'%g in x))
    for n in names:
        if n in ANI: w+=move(n,ANI[n])
        if n in P: w+=pick(n,*P[n],n+'_base' in ac)
        elif n in ANI: print('no click defined:',n)
    s=s[:a]+'<!-- BEGIN generated controls -->'+('\n'+ind).join(w)+'\n'+ind+s[b:]
    gone=[n for n in listed if n not in ac and not n.startswith('lbl_')]
    for n in gone: s=re.sub(r'[ \t]*<object-name>%s</object-name>\n'%re.escape(n),'',s)
    open(REPO+rel,'w').write(s); print(rel,len(names),'controls; effect added for',len(extra),'; removed',gone)
