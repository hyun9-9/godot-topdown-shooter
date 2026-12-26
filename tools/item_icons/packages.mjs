import {ink,white,red,blue,dark,grey,olive,cyan,gold,paper,shade,grad,path,line,rect,oval,dot,turn,place,fade,mirror,times,text,gleam,stud,leaf,drop,cross} from './paint.mjs';
export function sachet(c,art,angle=-8) {
  const edge=shade(c,-.38);
  return turn(angle,
    path('M23 12H105L103 25L109 96L104 117H24L19 95L25 25Z',grad(c),ink,2.8)+
    path('M103 26L107 97L99 108L92 92Z',edge)+path('M21 94L29 86L36 107L25 104Z',edge)+
    line('M25 22H103M25 107H103',edge,2)+times(15,i=>line('M'+(28+5*i)+' 14v5m0 91v5',edge,1.4))+
    art+gleam('M29 28L26 68M31 23H91')+fade(.22,path('M31 28L46 28L33 79Z','ffffff')));
}
export function carton(c,art,a=5){
  return turn(a,path('M17 24L81 16L112 29V99L47 114L17 98Z',grad(c),ink,2.8)+
    path('M17 24L47 38V114L17 98Z',shade(c,-.38),ink,1.8)+
    path('M17 24L81 16L112 29L47 38Z',shade(c,.42),ink,2)+
    line('M22 47L43 57M22 53L43 63M22 59L43 69',shade(c,.2),2)+
    path('M47 93L112 80V98L47 113Z',shade(c,-.21))+gleam('M50 41L108 33')+art);
}
export function bottle(c,cap,art,a=8){
  return turn(a,
    path('M47 25H81V33Q82 36 92 41L98 52L97 105Q95 119 64 119Q33 119 31 105L30 52L36 41Q46 36 47 33Z',grad(c,true),ink,2.8)+
    rect(43,12,42,20,4,grad(cap,true),ink)+times(7,i=>line('M'+(49+5*i)+' 16v11',shade(cap,-.3),1.3))+
    line('M35 104Q62 113 94 104',shade(c,-.38),2)+
    path('M31 51Q63 58 97 51L96 95Q63 103 32 95Z',grad(white,true),ink,1.4)+art+
    gleam('M42 41L37 49M37 55L38 89'));
}
export function tin(c,art,a=-10) {
  return turn(a,path('M18 34H110V93C109 115 19 115 18 93Z',grad(c,true),ink,2.7)+
    path('M18 87C19 108 109 108 110 87V96C109 115 19 115 18 96Z',grad('a6b6ba',true),ink,2)+
    oval(64,35,47,16,grad('c0d0ce'),ink,2.7)+oval(64,34,39,11,'none','68818a',2)+
    oval(76,34,11,5,'8d9ba1',white,3)+dot(62,34,2,dark)+art+gleam('M25 48V82'));
}
export function pack(c,art,angle=-8){
  return turn(angle,path('M11 36L94 23L119 38L116 90L36 106L10 86Z',grad(c),ink,3)+
    path('M11 36L36 54L36 106L10 86Z',shade(c,-.36),ink,2)+path('M11 36L94 23L119 38L36 54Z',shade(c,.41),ink,2)+
    line('M16 56L31 65M16 63L31 72M16 70L31 79',shade(c,.15),2)+
    gleam('M40 57L113 42')+turn(-10,art,76,73));
}
export function kernel(x,y,c=white){return turn(-30,oval(x,y,4.4,2,c),x,y);}
export const grain=turn(-30,line('M63 88L64 43','825329',3)+mirror(times(4,i=>turn(43,oval(57,49+i*8,4,8,grad('e7b746'),'885321',1.3),57,49+i*8)))+oval(64,38,4,8,gold,'885321',1.5));
const waves=(x,y,c,w)=>times(3,i=>line('M'+x+' '+(y+i*5)+'q7 -6 14 0t14 0t14 0t14 0',c,w));
const pill=(x,y,c)=>turn(32,rect(x-9,y-19,18,38,9,grad(white),ink)+path('M'+(x-9)+' '+y+'v-11a9 9 0 0 1 18 0v11Z',c,ink,1.4),x,y);
const noodles=oval(65,78,28,13,'ad3821',white,3)+waves(37,73,'ffca49',2.7)+dot(53,74,6,white)+dot(53,74,3,gold)+line('M69 82l6 -6M81 75l7 -3','b3d864',4);
const fish=path('M36 72Q48 54 75 68L91 57L91 81L75 73Q52 88 36 72Z',grad('336ba0'),ink,1.8)+dot(46,71,2,white);
const bowl=path('M30 72Q35 103 64 102Q94 103 99 72Z',grad('f8efdb'),ink,2)+oval(64,72,34,13,'df5a31',white,3)+
  rect(43,66,15,8,2,'ffd677')+rect(64,74,16,6,2,'984027')+line('M66 68l7 2M51 77l4 3M82 68l5 4','92c948',4);
const stick=(c,str,art)=>turn(34,rect(46,10,36,108,1,grad(c,true),ink,3)+rect(46,15,36,6,0,shade(c,-.35))+rect(46,105,36,6,0,shade(c,-.35))+
  times(str.length,i=>text(64,43+20*i,str[i],19,c==='edb32e'?dark:white))+art);
const peach=dot(54,74,15,grad('ffab37'),'ed532a',2)+dot(70,74,16,grad('ffd243'),'ed532a',2)+leaf(62,64)+gleam('M43 74l7 -9');
const soupCup=turn(10,path('M14 30H114L100 106Q61 121 28 106Z',grad('d93324',true),ink,3)+
  path('M27 92Q64 104 102 92L99 106Q64 118 29 106Z',grad(white,true))+
  oval(64,30,52,14,grad(red),white,4)+oval(64,30,41,9,'bd2622',gold,2)+
  path('M79 20L107 22L113 32Z',white)+text(64,72,'라면',24,white)+waves(36,80,gold,2)+gleam('M23 47L27 76'));
export const food={
  cup_ramen:soupCup,
  instant_rice:turn(-12,path('M12 54L27 91Q66 118 101 91L116 54Z',grad('dedbd4',true),ink,3)+
    times(7,i=>line('M'+(29+i*11)+' 70l'+(3-i)+' 19','9aa6a2',2))+
    oval(64,52,53,29,white,ink,3)+oval(64,52,48,24,'d14a38')+oval(64,51,29,19,white)+
    text(62,60,'밥',24,'b42a20')+path('M91 69L110 78L109 56Z','ead5b3',ink,1.6)),
  tuna_can:place(64,66,1.05,tin('f3bb36',fish+text(64,95,'참치',13,ink))),
  seaweed:sachet('276753',text(64,48,'김',23)+turn(-15,times(3,i=>rect(39+i*3,57+i*5,48,28,2,grad('263f36'),'abc481',1.5))+
    times(7,i=>kernel(50+(i*13)%38,73+i*3,'718453'))),8),
  choco_pie:pack('bd2e36',oval(76,78,28,15,grad('613120'),ink)+oval(76,75,27,12,white)+oval(76,69,27,12,grad('8d4627'),'562917',2)+gleam('M57 68l9 -4')),
  hardtack:sachet('dbb479',text(64,47,'건빵',19,'533e28')+times(3,i=>turn(-35+i*30,rect(31+17*i,55+i*8,26,22,6,grad('f8ce7b'),'986032',2)+
    dot(39+i*17,66+i*8,1.8,'935c2d')+dot(49+i*17,66+i*8,1.8,'935c2d'),43+17*i,66+8*i))),
  ration:sachet('757953',path('M25 30L52 24L69 35L102 28L92 61L45 73L24 56Z','454f37')+
    text(64,51,'전투식량',16)+line('M39 82H87M39 90H77M39 98H66',dark,3)+rect(38,59,51,12,1,'c9b783')),
  field_stew:sachet('984732',text(64,50,'육개장',17)+bowl,5),
  food:tin('8f4932',rect(34,53,60,37,5,grad('efe1ae'))+place(64,72,.69,grain),6),
  porridge:sachet('f0b536',text(64,48,'호박죽',17,'8c3722')+path('M32 75Q37 105 64 100Q92 103 97 75Z',grad(white),ink)+
    oval(64,75,32,13,'eb8f23',white,3)+kernel(60,72)+kernel(70,75)+leaf(58,76),-4),
  peach:tin('ff8367',peach,9),
  dried_squid:turn(-13,path('M18 47L33 22L64 8L96 24L109 48L89 51L80 75H45L36 51Z',grad('bc6138'),ink,3)+
    path('M64 12L40 50L49 71L80 72L89 49Z',grad('e1a269'),'994128',2)+
    times(5,i=>line('M42 '+(34+7*i)+'l43 1','a84a25',2))+
    times(7,i=>line('M'+(43+i*7)+' 75q'+(i-3)*6+' 14 '+(i-3)*7+' '+(26+i%3*6)+'q3 8 7 0','d88a50',5))+
    line('M44 80H82',white,5)),
  water:bottle('91d8f5','2585ca',rect(31,59,66,32,2,grad('368aca',true))+drop(64,74,13,'e7ffff')),
  barley_tea:bottle('c77d24','975025',place(47,75,.65,grain)+text(76,80,'보리',14,'714221'),-10),
  soy_milk:carton('d6e895',turn(-7,text(79,68,'두유',18,'355137')+oval(76,84,12,7,'ca8b48')+leaf(78,81))),
  misugaru:sachet('f2d496',text(64,46,'미숫가루',16,'783f24')+place(63,75,.86,grain),11),
  coffee_mix:stick('edb32e','커피',oval(64,86,12,8,'683522')+line('M57 90l15 -8','c49258',2)),
  red_ginseng:stick('9c1e2c','홍삼',line('M61 72l-3 18M62 78l10 4l-3 13M60 87l6 12M55 79l-3 9',gold,3)),
  plum_juice:bottle('8cad47','51753b',dot(53,75,14,grad('739c27'))+dot(73,79,12,grad('b5c94d'))+leaf(66,71),-11),
  canteen:turn(14,rect(49,10,30,20,4,grad('434838',true),ink)+path('M42 31Q63 22 86 31L103 56L101 100Q96 121 64 115Q22 119 24 97L22 55Z',grad(olive),ink,3)+
    path('M23 59L39 63L32 105L24 100Z','59623e')+rect(41,54,46,42,10,grad('8b9462'),'515935',2)+drop(64,77,11,'dace8d')+gleam('M31 52l13 -15')),
  water_tablet:turn(32,rect(42,15,44,99,8,grad(white,true),ink,3)+rect(41,11,46,19,4,grad('5dbfbd',true),ink)+
    rect(42,46,44,44,1,grad('007e90',true))+drop(63,67,13,white))+oval(93,98,17,10,grad('c0dbd7'),ink)+oval(93,94,17,9,white,ink),
};
export const medicine={
  disinfectant:bottle('8c4823',white,cross(64,75,16,'1b9e87')+rect(33,53,62,5,0,'43b2a4'),-5),
  painkiller:turn(-22,rect(26,13,74,101,7,grad('a3bdcc'),ink,3)+times(6,i=>dot(46+33*(i%2),32+31*Math.floor(i/2),12,grad('fbfded'),'58829c',2)))+place(95,85,1.26,pill(64,64,red)),
  medkit:turn(-9,rect(40,14,48,31,8,'none','afc1c0',10)+rect(11,30,106,77,12,grad(red),ink,3)+
    rect(12,40,104,11,1,'842c2e')+mirror(rect(26,39,12,16,2,grad(grey),ink))+dot(64,73,24,white)+cross(64,73,17)+gleam('M21 35H98')),
  splint:turn(25,mirror(rect(28,10,24,106,7,grad('cd8f53',true),ink)+line('M35 18v92','9e6339',2))+
    times(2,i=>rect(20,29+48*i,88,19,3,grad(paper),ink)+line('M25 '+(37+48*i)+'h76','c29571',2))),
  medicine:turn(-18,place(39,59,1.66,pill(64,64,red))+place(88,66,1.57,pill(64,64,blue))),
  bandage:turn(-18,path('M17 35H77L109 75V100H18Z',grad('c6b7a0'),ink)+
    rect(15,30,55,65,4,grad('fff3d8'),ink)+times(6,i=>line('M20 '+(38+i*10)+'h43','b1a797',1.4))+
    oval(70,62,23,33,grad(white),ink)+oval(70,62,16,24,'none','bdaf93',2)+oval(70,62,10,15,'887667')+
    path('M48 87Q74 95 108 76L114 94Q92 110 52 102Z',grad(paper),ink)),
  gauze:pack('d9f2ee',cross(77,72,15,'279d93'),8)+turn(-14,rect(18,67,54,40,4,grad(white),ink)+times(6,i=>line('M'+(24+8*i)+' 70v34M20 '+(72+i*6)+'h46','c8c4ae',1))),
  surgical_tape:turn(-25,oval(53,51,35,28,'none','b78358',18)+oval(54,46,35,28,'none','f5d5a0',19)+
    rect(14,70,107,32,14,grad('d5a579'),ink)+rect(50,72,30,28,5,paper)+
    times(4,i=>dot(29+i%2*10,82+9*Math.floor(i/2),2,'77462e')+dot(91+i%2*10,82+9*Math.floor(i/2),2,'77462e'))),
  field_dressing:turn(21,rect(22,13,84,101,10,grad('6b7756'),ink,3)+times(2,i=>rect(23,24+62*i,82,14,2,'3b4636'))+
    rect(37,39,54,47,2,grad('e4d8af'),ink)+cross(64,62,16)),
  rehydration:sachet('ece8de',path('M22 76L103 50V92L27 103Z','508fd1')+drop(55,62,22,'239ac8')+cross(79,77,11,white)),
  cold_pack:sachet('5daee4',times(3,i=>turn(i*60,line('M64 35V94M55 44L64 53L73 44M55 86L64 77L73 86',white,5))),10),
  pain_patch:pack('459984',text(74,81,'파스',24),-11)+turn(15,rect(13,78,50,30,5,grad('fde09f'),ink)+line('M38 79v28','c2875c',2)),
  alcohol_swab:sachet('f1f1ee',rect(23,36,82,23,0,'267ca2')+text(64,53,'소독솜',15)+drop(47,80,12,'41b2bc'),-15)+
    turn(13,rect(63,64,42,39,3,grad('e0e7e1'),'8ea1ad',2)),
  saline:turn(10,rect(29,11,70,91,11,grad('a1dce2'),ink,3)+rect(47,98,10,18,2,white,ink)+rect(70,98,12,21,2,blue,ink)+
    rect(49,17,30,6,3,dark)+rect(34,36,60,47,5,white)+text(64,57,'0.9%',17,blue)+line('M43 68H83M43 75H75',grey,2)+gleam('M34 31H89')),
};
