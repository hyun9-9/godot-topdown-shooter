import {ink,white,red,blue,dark,grey,olive,cyan,gold,paper,shade,grad,path,line,rect,oval,dot,turn,place,fade,mirror,times,text,gleam,stud,leaf,drop,bolt} from './paint.mjs';
import {sachet,carton} from './packages.mjs';
const stripe=(x,y,w,c)=>rect(x,y,w,4,1,c)+rect(x,y+6,w,2,1,c);
const sock=path('M39 16H83V63L101 80Q111 101 91 104L52 89Q37 85 39 66Z',grad('afbdc2'),ink,3)+
  path('M40 63L58 62L55 89Q36 83 40 63M94 76Q82 77 77 99L91 104Q116 100 94 76',grad('687782'))+
  stripe(40,29,42,'93442a')+rect(36,12,50,13,2,grad(white),ink)+gleam('M47 40V57');
const battery=(c)=>rect(38,19,52,91,7,grad('303c4d',true),ink,3)+rect(38,18,52,30,5,grad(c,true),ink)+
  oval(64,20,26,9,'abbbc4',ink)+oval(64,16,10,6,white,grey,3)+oval(64,108,25,6,grad(grey),ink)+bolt(64,73,19,gold);
const plug=(x,y,r)=>dot(x,y,r,'758897',ink,2)+dot(x,y+1,r-2,'aeb9c1')+dot(x-r*.45,y+1,2.5,ink)+dot(x+r*.45,y+1,2.5,ink);
export const utility={
  heat_pad:sachet('ec6842',path('M64 30Q77 48 71 58L81 47Q102 80 68 90Q34 91 45 57L53 63Z',grad(gold),'ae302e',2)+
    path('M64 58Q79 74 65 83Q52 80 64 58',white)+text(64,102,'핫팩',15,white)),
  foil_blanket:turn(-24,rect(25,19,76,92,4,grad('ccb776',true),ink,3)+
    path('M27 20L52 46L79 19L98 43L85 98L65 110L48 81L28 105Z',grad('d9e2e5'))+
    path('M52 46L68 20L79 20M52 46L98 43L65 109Z','f4f5d3')+
    path('M27 20L52 46L27 72M98 43L83 55L86 98Z','667e87')+
    rect(23,52,80,31,0,grad('cf8521'),ink)+text(63,74,'보온',18)),
  thick_socks:turn(21,place(78,61,1,sock))+turn(-20,place(44,68,.97,sock)),
  butane:turn(20,rect(39,24,51,91,8,grad(grey,true),ink)+oval(64,112,24,6,grad('cacbc4'),ink)+
    rect(40,37,49,68,1,grad(red,true))+oval(64,28,25,8,'c3d6da',ink)+rect(49,11,30,20,4,grad('c73421',true),ink)+
    rect(40,46,49,12,1,grad(white,true))+text(64,79,'부탄',17)+stripe(41,90,47,gold)+gleam('M44 42V87')),
  scarf:turn(-10,times(6,i=>line('M'+(25+i*5)+' 97l-4 17M'+(76+i*5)+' 92l5 16','c1383c',4))+
    path('M41 36L67 48L54 102L19 100ZM57 43L82 39L105 95L71 101Z',grad('a13d45'),ink,3)+
    stripe(26,80,31,'e1b970')+turn(-16,stripe(71,80,30,'e1b970'),86,80)+
    oval(64,36,48,23,'682637',ink,3)+oval(64,34,32,10,ink)+path('M15 33Q42 62 113 33L109 58Q57 82 19 60Z',grad('c5464c'),ink)+
    times(6,i=>line('M'+(27+i*14)+' '+(48+Math.sin(i*.6)*6)+'l3 10','702738',2.5))),
  work_rag:turn(-9,path('M16 40L90 18L118 79L103 89L106 98L22 110L11 96Z',grad('ab9679'),ink,3)+
    path('M17 40L70 53L106 97L74 85L22 106L11 96Z','786650')+path('M17 40L88 19L109 67L69 53Z',grad('bcad92'),ink)+
    line('M25 42L83 25L100 60M27 87L68 66L96 93','79544a',3)+oval(71,41,9,5,'76634d')+dot(48,45,4,'6e6048')),
  wet_wipes:turn(-10,path('M6 45L23 43L34 34H96L104 40L121 41L118 93L98 91L88 99H36L18 93H8Z',grad('41aa9e'),ink,3)+
    path('M17 73L35 83L98 82L117 72L116 91H98L86 97H37L16 89Z','17777a')+
    rect(32,40,65,39,10,grad('fafff4'),ink)+oval(64,58,23,10,'33686e')+
    path('M46 59L53 27L69 18L89 27L76 60Z',grad('eef6fb'),grey,1.8)+line('M64 58L73 31','b1d0d2',3)),
  soap:turn(-21,rect(16,40,96,62,21,grad('56a797'),ink,3)+rect(14,29,96,57,22,grad('99e2c9'),ink,2.4)+
    oval(62,57,29,15,'none','4c938e',3)+leaf(53,64)+gleam('M23 48Q25 36 46 36'))+
    times(3,i=>dot(79+i*11,17+i*i*6,5+i*2,'b8e9ee','efffff',2)),
  towel:turn(-12,times(3,i=>rect(16+i*3,65-22*i,93,34,10,grad(i===1?'538eb4':'a9cece'),ink)+
    line('M24 '+(85-22*i)+'h80','456475',2)+rect(82+i,67-22*i,9,28,0,white))+
    gleam('M33 27H88')),
  wash_kit:turn(-12,rect(25,21,24,64,6,grad('25a89f'),ink)+rect(30,11,15,15,2,white,ink)+
    path('M57 17L89 17L81 78H61Z',grad('e5eaed'),ink)+stripe(59,29,27,blue)+
    line('M93 86L101 24','d5edfa',7)+rect(94,15,14,26,3,'77a5d1',ink)+
    rect(14,55,100,54,13,grad('506798'),ink,3)+line('M17 68H112',ink,5)+rect(79,68,8,20,2,grad(gold),ink)+
    gleam('M24 60H97')),
  batteries:turn(-14,place(42,69,.83,battery('e79138')))+turn(13,place(82,60,.91,battery('d98244'))),
  power_strip:turn(-38,line('M10 67Q-1 63 12 45L31 28','9badb9',7)+rect(7,45,114,39,8,grad('c8d4dc'),ink,3)+
    rect(15,54,15,21,3,grad(red),ink)+gleam('M19 58h7')+times(3,i=>plug(48+29*i,65,12))+gleam('M16 49H112')),
  extension:turn(-16,oval(59,66,36,40,'none',ink,15)+oval(59,66,36,40,'none','e0d5bd',10)+
    oval(66,68,24,26,'none','9dafa8',6)+line('M36 96Q65 120 96 79','ded9cc',8)+
    rect(20,46,19,36,4,grad('475b6d'),ink)+rect(22,27,15,19,2,grad('cadce4'),ink)+
    rect(90,48,18,38,3,grad('345058'),ink)+rect(93,34,12,14,1,grad(white),ink)+rect(43,85,22,29,4,'505d62',ink)),
  field_wire:turn(14,rect(39,9,50,110,6,grad(olive),ink)+rect(21,22,86,84,5,grad('38473f'),ink)+
    times(9,i=>rect(24,24+i*9,80,9,4,grad('6e8160',true),ink,1.6))+
    mirror(rect(17,19,11,92,3,grad(grey),ink))+line('M37 74Q93 36 100 82L103 93','9f6842',6)+
    line('M40 79Q74 58 117 100','e89a4e',4)),
  parcel:carton('bd8859',path('M42 21L70 35V64L87 60V32L59 18Z',grad('e6bd85'))+rect(55,72,38,18,1,white)),
};
