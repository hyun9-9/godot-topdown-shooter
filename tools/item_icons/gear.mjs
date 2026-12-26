import {ink,white,red,blue,dark,grey,olive,cyan,gold,paper,shade,grad,path,line,rect,oval,dot,turn,place,fade,mirror,times,text,gleam,stud,cross} from './paint.mjs';
const metal='a6bbc3', leather='87533b', steel='536678', sand='c6b9a4';
const prism=(d,c)=>path(d,grad(c),ink,2.6);
const panel=(x,y,w,h,c,r=2)=>rect(x,y,w,h,r,grad(c),ink);
const seam=(x,y,w,c=white)=>fade(.55,line('M'+x+' '+y+'h'+w,c,1.5));
const brass=(tall)=> {
  const y=tall?51:60;
  return prism(tall?'M57 44Q57 21 64 10Q71 21 71 44L75 53H53Z':'M50 60V46Q50 23 64 23Q78 23 78 46V60Z','d87739')+
    path(tall?'M56 39H72V49L78 59V107H50V59L56 49Z':'M48 51H80V105H48Z',grad('d5a046',true),ink)+
    rect(48,103,32,6,1,grad('9c6d2c',true),ink)+rect(46,109,36,7,1,grad('edbc68',true),ink)+
    line('M56 '+(y+8)+'V98','fff6a1',3);
};
const rails=(x,y,n,step=5)=>times(n,i=>rect(x+i*step,y,2.7,9,.8,'263241'));
export const arms={
  fist:turn(-16,prism('M24 55L25 39L38 22L86 25L103 39L108 69L93 92L89 113H32L35 94L18 72Z','d59061')+
    times(4,i=>turn((i-1)*4,rect(24+20*i,21+Math.abs(i-1)*5,21,42-(i===3?6:0),9,grad('e9ab78'),ink)+gleam('M'+(30+i*20)+' '+(31+Math.abs(i-1)*5)+'l7 -2'),34+i*20,60))+
    path('M32 88L20 77Q9 64 23 53L53 47Q74 53 61 66L48 70L55 83','f2b47b',ink,3)+line('M50 69L76 72L86 65M34 95L65 98','9b5137',3)+gleam('M21 62L45 54')),
  pipe:turn(-41,rect(12,52,105,23,3,grad('849ba8'),ink,3)+rect(11,55,104,5,1,'d8e3df')+
    rect(10,65,105,7,1,'3d525e')+rect(10,51,34,25,3,grad('a64e2e'),ink)+
    times(5,i=>line('M'+(14+i*6)+' 53l-2 19','693728',2))+panel(96,45,25,36,'888e8a',4)+
    panel(89,49,10,29,'bd7748')+oval(119,63,6,17,'27353d','b6c8c8',3)+line('M53 61l8 -1M75 67l6 2','b7805f',3)),
  knife:turn(-43,prism('M46 48L123 49Q115 68 92 75L46 77Z',metal)+path('M54 69L117 54Q104 73 88 74H54Z','eef5ed')+
    line('M60 56H101',steel,3)+panel(7,52,45,22,leather,5)+times(2,i=>stud(17+i*20,63))+
    panel(46,44,7,40,metal)+gleam('M55 51H114')),
  pistol:turn(-22,prism('M15 36H111L110 63H65L61 74L48 105H15L30 63L13 58Z',steel)+
    panel(16,32,98,25,'637993')+path('M17 36L111 35V42H17Z','aec6d1')+rails(22,43,5)+
    path('M32 63H56L44 100H20Z',grad('46382f'),ink)+times(5,i=>line('M'+(35-i*2)+' '+(68+i*6)+'h14','ae7653',2))+
    line('M81 59L76 75Q70 80 54 78M64 58Q60 66 67 68',ink,5)+rect(19,26,14,6,1,dark)+rect(101,27,8,6,1,red)+stud(49,59)),
  rifle:turn(-37,place(64,64,1.04,prism('M1 52H29L42 57V66L26 69L8 84H1Z','916041')+
    prism('M40 60H52L46 84H32Z',dark)+prism('M59 62H72Q73 76 85 87L68 94Q58 84 59 62','6b7e88')+
    line('M64 74L73 89M68 70L79 85',ink,1.7)+panel(30,46,49,21,steel)+panel(73,48,30,15,leather)+
    rect(103,51,24,7,1,'9fb6bd',ink,2)+rect(118,49,7,11,1,dark)+panel(46,36,28,10,dark)+
    rect(43,34,6,14,1,grey,ink,1.6)+rect(70,34,9,14,2,grey,ink,1.6)+gleam('M34 49H70M4 55H25')+rails(78,51,5)+stud(55,57))),
  grenade:turn(21,oval(39,33,16,17,'none','a9b7b6',5)+panel(44,14,32,26,'65746e')+
    prism('M35 36L69 31L89 48L95 82L79 110L45 115L25 96L22 65Z',olive)+
    path('M27 54L40 38L61 34L43 97L29 87Z','a8b467')+
    line('M24 59L56 55L90 53M22 80L60 78L93 76M30 102L84 97M43 36L37 77L47 112M64 34L71 79L65 111','36472d',4)+
    path('M35 37L73 29L79 39L36 46Z',gold,ink)+prism('M42 14L81 13L108 47V91H99L96 50L74 25H42Z',grey)+stud(57,21)),
  '9mm':turn(-18,place(42,66,.86,brass(false))+place(77,60,.93,brass(false))),
  '556':turn(18,place(40,66,.91,brass(true))+place(74,60,1,brass(true))),
  parts:turn(14,times(8,i=>turn(i*45,rect(55,13,18,27,2,grad(grey),ink),64,64))+
    dot(64,64,38,grad('92a7b6'),ink,3)+dot(64,64,28,'556979',metal,3)+dot(64,64,16,'223444',ink)+
    turn(26,prism('M49 27L61 14V34L74 35L77 14L87 26L85 44L74 53L73 103L66 112L55 106L57 52L46 40Z','e5af52')+dot(65,100,4,ink))),
};
const pocket=(x,y,w,h,c)=>panel(x,y,w,h,c,3)+rect(x,y,w,h*.38,2,grad(shade(c,.18)),ink,1.8)+seam(x+3,y+3,w-6)+rect(x+w/2-3,y+h*.28,6,h*.31,1,dark);
function jacket(military) {
  const c=military?sand:'e3982e', shadow=shade(c,-.37);
  return mirror(prism('M47 21L22 30L7 80L21 88L37 58L45 66Z',c)+prism('M9 75L24 82L21 94L5 86Z',shadow)+line('M16 64L25 58L18 57',shadow,2))+
    prism('M46 20L64 29L82 20L97 33L96 68L101 108L65 114L27 108L32 69L31 33Z',c)+
    path('M33 41L45 75L40 100L79 100L95 75L98 106L64 112L30 107L34 76Z',shadow)+
    gleam('M24 35L43 26M47 99L67 97')+line('M32 102L65 106L97 102',shadow,3)+
    path('M44 20Q64 40 84 20L80 14Q64 21 48 14Z',dark,ink)+
    (military?line('M64 28V110',dark,3)+mirror(prism('M46 16L33 27L51 49L63 33Z',paper)+pocket(36,54,22,23,'a9a393'))+rect(71,45,18,4,1,'547963'):
    path('M45 20Q64 49 83 20L82 28Q64 51 46 28Z','89532d'));
}
function pants(c,combat) {
  return prism('M31 11H97L101 43L96 115L72 118L64 62L55 118L31 115L26 43Z',c)+
    mirror(path('M29 41L39 53L37 97L55 88L48 102L54 108L52 114L33 112Z',shade(c,-.33))+
    line('M33 42L47 30M37 76L54 71M41 79L52 80',shade(c,-.4),2.5)+
    panel(30,104,25,11,shade(c,-.18))+(combat?pocket(20,46,27,28,'aa9d80'):'')+gleam('M37 25L34 32'))+
    panel(30,11,68,11,shade(c,-.3))+panel(57,12,15,11,grey)+line('M64 24V40L59 46',dark,2);
}
function boot(c,military) {
  const base=prism('M31 16L75 20L71 50L88 74L110 81Q121 88 116 103L18 107L13 81L23 62Z',c);
  return turn(-9,base+path('M20 82L30 63L38 36L50 48L54 83L79 92L109 85L116 100H22Z',shade(c,-.25))+
    prism('M24 18L36 12L78 18L77 31L22 34Z',shade(c,-.22))+
    line('M21 82L46 73L56 84L83 91',shade(c,-.45),3)+
    times(military?5:3,i=>line('M'+(49+i*4)+' '+(40+i*8)+'l24 -4',military?paper:grey,3))+
    path('M15 94L62 96L116 90L118 103L77 110H53L45 106L42 111H15Z',grad('384351'),ink)+
    times(6,i=>rect(21+15*i,103,7,6,1,ink))+gleam('M85 80L104 84'));
}
function glove(c,combat) {
  return turn(14,prism('M39 93L17 66Q8 44 23 48L36 61L29 24Q30 12 42 19L49 47L47 16Q53 6 61 14L66 45L68 13Q76 5 82 19L82 50L90 28Q100 20 103 35L99 71L87 99Z',c)+
    line('M38 65L50 76L54 86M91 48L81 79',shade(c,-.45),3)+
    prism('M38 89L89 92L86 114L34 111Z',shade(c,-.18))+
    (combat?panel(44,52,47,18,dark,6)+times(4,i=>panel(45+i*11,51,10,13,grey,4))+panel(59,94,20,13,grey):line('M40 103L85 105',red,6)+gleam('M38 27L43 46M55 19L58 42')));
}
export const gear={
  basic_shirt:jacket(false),basic_pants:pants('505a77',false),basic_boots:boot('ebe4d0',false),basic_gloves:glove('f5e5c5',false),
  uniform_jacket:jacket(true),cargo_trousers:pants(sand,true),boots:boot('544d47',true),gloves:glove('576674',true),
  belt:turn(-12,oval(64,60,51,30,grad(leather),ink)+oval(64,56,40,16,'273240',ink)+
    path('M13 56Q64 90 115 56L115 79Q64 115 13 79Z',grad('925b39'),ink)+
    times(3,i=>dot(22+i*10,76+i*3.3,2,ink))+rect(54,70,36,27,4,'none',metal,7)+line('M60 83H77',white,4)),
  carrier_vest:mirror(prism('M18 89L28 37L24 16L43 12L56 51Z',steel)+panel(28,26,19,12,metal))+
    prism('M33 40H95L111 65L109 108L64 115L19 108L17 65Z',steel)+panel(40,48,48,18,dark)+
    times(3,i=>pocket(24+27*i,74,25,30,'627683'))+line('M48 57H80',paper,4),
  pouches:turn(-11,prism('M12 43L106 27L117 92L23 105Z',dark)+
    times(3,i=>pocket(14+i*32,40-i*4,31,59,'797965')+panel(19+i*32,27-i*4,21,13,steel))),
  pack:panel(48,9,32,20,leather,7)+mirror(pocket(9,59,25,45,olive))+
    panel(25,17,78,97,olive,16)+panel(21,20,86,34,'89985a',10)+line('M29 48H99',dark,4)+
    mirror(panel(35,22,10,48,'434f3f')+panel(33,47,14,10,grey))+pocket(35,69,58,37,'81904c')+cross(64,91,9,paper),
  helmet:turn(7,prism('M15 72L20 46Q34 12 70 16Q109 17 116 58L109 86L87 109L44 108L27 92Z','d6d7d0')+
    path('M19 59L76 48L115 54L108 82L77 91L28 84Z',grad('304257'),ink,3)+
    path('M44 58L70 54L48 82L36 81Z','7d9eab')+path('M83 54L91 55L71 83H64Z','52748a')+
    panel(11,55,16,32,grey)+line('M49 97L80 99','687683',4)+gleam('M34 40Q43 26 68 25')),
};
