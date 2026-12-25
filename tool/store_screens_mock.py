"""Макет скриншотов для магазинов: 6 кадров App Store 6,9″ (1320 × 2868)."""
import re, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R='/home/user/TeddyTales/'; O='/tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/store/'
W33='/tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/w33/'
SW,SH=1320,2868
def nunito(size,weight='ExtraBold'):
    f=ImageFont.truetype(R+'assets/fonts/Nunito.ttf',size)
    try: f.set_variation_by_name(weight)
    except Exception: pass
    return f
# ---- места вещей игровой
src=open(R+'lib/game/room_renders.dart').read()
def rr(key):
    m=re.search(r"'%s': RoomRender\(\s*([\d.]+),\s*([\d.]+),\s*([\d.]+),\s*([\d.]+)"%re.escape(key),src)
    return tuple(float(v) for v in m.groups())
SET=[('wall_pic_left','pic_bear'),('wall_pic_right','pic_heart'),('wall_shelf','shelf_house'),('floor_left','armchair_bean'),
     ('floor_right','plant'),('corner_right','basket'),('rug','rug')]
FRONT=[('toy_left','bunny'),('toy_right','cubes')]
def frame_cover(img):        # кадр 941 × 1672 на экран 1320 × 2868: по высоте, середина
    k=SH/1672; w=round(941*k); im=img.resize((w,SH),Image.LANCZOS); x=(w-SW)//2
    return im.crop((x,0,x+SW,SH)), k, -x
def place(canvas,layer,frac,k,dx):
    x,y,w,h=frac; W,H=941*k,1672*k
    im=layer.resize((max(1,round(w*W)),max(1,round(h*H))),Image.LANCZOS)
    canvas.alpha_composite(im,(round(x*W+dx),round(y*H)))
def bear(canvas,png,h,cx,top):
    im=Image.open(O+png).convert('RGBA').resize((round(h),round(h)),Image.LANCZOS)
    canvas.alpha_composite(im,(round(cx-h/2),round(top)))
def nursery(bears):
    bg,k,dx=frame_cover(Image.open(R+'assets/rooms/nursery3d.jpg').convert('RGB')); c=bg.convert('RGBA')
    for p,i in SET: place(c,Image.open(R+'assets/rooms/nursery/items/%s__%s.webp'%(p,i)).convert('RGBA'),rr('nursery.%s/%s'%(p,i)),k,dx)
    base=SH*0.5; standY=0.80*SH
    for png,kk,cx in bears:
        h=base*kk; top=standY-base+0.955*(base-h); bear(c,png,h,cx,top)
    for p,i in FRONT: place(c,Image.open(R+'assets/rooms/nursery/items/%s__%s.webp'%(p,i)).convert('RGBA'),rr('nursery.%s/%s'%(p,i)),k,dx)
    return c
def bath():
    fr=Image.open(W33+'bath_frame.png').convert('RGB'); fh=round(SW*1672/941); ft=SH-fh
    c=Image.new('RGB',(SW,SH)); f2=fr.resize((SW,fh),Image.LANCZOS); c.paste(f2,(0,ft))
    c.paste(f2.crop((0,0,SW,max(2,round(0.0055*fh)))).resize((SW,ft+1),Image.BICUBIC),(0,0))
    c=c.convert('RGBA'); base=SH*0.5; standY=ft+0.833*fh; h=base*0.88; top=standY-base+0.955*(base-h)
    bear(c,'boy_happy.png',h,SW/2,top)
    # пузыри у мишка: прозрачные, ободок и блик
    lay=Image.new('RGBA',(SW,SH),(0,0,0,0)); d=ImageDraw.Draw(lay); rng=np.random.default_rng(3)
    for _ in range(16):
        x=rng.uniform(240,1080); y=rng.uniform(1250,2150); r=rng.uniform(20,52)
        d.ellipse((x-r,y-r,x+r,y+r),fill=(220,236,255,26),outline=(255,255,255,150),width=3)
        d.arc((x-r*0.8,y-r*0.8,x+r*0.8,y+r*0.8),200,260,fill=(255,255,255,210),width=5)
        d.ellipse((x+r*0.25,y+r*0.25,x+r*0.45,y+r*0.45),fill=(255,214,236,90))
    c.alpha_composite(lay.filter(ImageFilter.GaussianBlur(0.8)))
    return c
def kitchen():
    img=Image.open(R+'assets/rooms/kitchen.jpg').convert('RGB'); bg,k,dx=frame_cover(img); c=bg.convert('RGBA')
    W,H=941*k,1672*k
    # голова рига — его коробка на кухне (KitchenBear.left/top/side)
    side=640/941*W; head=Image.open(O+'boy_head.png').convert('RGBA').resize((round(side),round(side)),Image.LANCZOS)
    c.alpha_composite(head,(round(146/941*W+dx),round(611/1672*H)))
    for name,fr in (('seat_body',(0.340064,0.540670,0.306057,0.067584)),):
        place(c,Image.open(R+'assets/rooms/kitchen/%s.webp'%name).convert('RGBA'),fr,k,dx)
    # передний край стола — поверх
    t0,t1=round(0.6065*H),round((0.6065+0.1565)*H)
    tb=img.resize((round(W),round(H)),Image.LANCZOS).crop((-dx,t0,-dx+SW,t1)); c.paste(tb,(0,t0))
    for name,fr in (('seat_paw_left',(0.335648,0.579427,0.092593,0.037760)),('seat_paw_right',(0.5625,0.579427,0.086806,0.037760))):
        place(c,Image.open(R+'assets/rooms/kitchen/%s.webp'%name).convert('RGBA'),fr,k,dx)
    dish=Image.open(R+'assets/rooms/kitchen/dishes/pasta.webp').convert('RGBA'); dw=0.2*W; dhh=dw*dish.height/dish.width
    dish=dish.resize((round(dw),round(dhh)),Image.LANCZOS); c.alpha_composite(dish,(round(0.49*W+dx-dw/2),round(0.655*H-dhh/2)))
    return c
def emotions():
    c=Image.new('RGBA',(SW,SH),(255,246,238,255)); d=ImageDraw.Draw(c)
    items=[('boy','emo_laugh','Смех'),('girl','emo_love','Любовь'),('boy','emo_surprised','Удивление'),
           ('boy','emo_sad','Грусть'),('boy','emo_delight','Восторг'),('girl','emo_laugh','Радость'),
           ('boy','emo_upset','Обида'),('boy','emo_sleepy','Сонный'),('boy','emo_anger','Злость')]
    T=380; gx=(SW-3*T)//4
    for i,(h,cl,lab) in enumerate(items):
        r_,q=divmod(i,3); x=gx+q*(T+gx); y=880+r_*(T+150)
        face=Image.open(O+'%s_%s.png'%(h,cl)).convert('RGBA').crop((262,90,762,590)).resize((T,T),Image.LANCZOS)
        tile=Image.new('RGBA',(T,T),(252,226,214,255) if h=='boy' else (226,240,226,255)); tile.alpha_composite(face)
        m=Image.new('L',(T,T),0); ImageDraw.Draw(m).rounded_rectangle((0,0,T-1,T-1),radius=70,fill=255)
        c.paste(tile,(x,y),m)
        f=nunito(52,'Bold'); tw=d.textlength(lab,font=f); d.text((x+(T-tw)/2,y+T+18),lab,fill=(110,80,64),font=f)
    return c
def growth():
    c=Image.new('RGBA',(SW,SH),(255,246,238,255))
    # пол-дуга
    d=ImageDraw.Draw(c); d.ellipse((-300,2230,SW+300,3200),fill=(248,226,214,255))
    labels=[('Малыш',None,0.62),('Первые шаги','boy_happy.png',0.80),('Подрастает','boy_happy.png',0.88),('Взрослый','boy_happy.png',0.95)]
    base=860; floor=2330; xs=[185,465,775,1100]
    # малыш: тело листа + голова рига (BabyBody.sitBox), ×0,8
    body=Image.open(R+'assets/rooms/nursery/baby_sit.webp').convert('RGBA')
    art=Image.new('RGBA',(1024,1024)); art.alpha_composite(body.resize((800,590),Image.LANCZOS),(180,430))
    art.alpha_composite(Image.open(O+'boy_head.png').convert('RGBA'))
    for (lab,png,kk),x in zip(labels,xs):
        h=base*kk
        im=(art if png is None else Image.open(O+png).convert('RGBA')).resize((round(h),round(h)),Image.LANCZOS)
        feet=0.955 if png else 941/1024
        c.alpha_composite(im,(round(x-h/2),round(floor-feet*h)))
        f=nunito(44,'Bold'); tw=d.textlength(lab,font=f); d.text((x-tw/2,floor+70),lab,fill=(110,80,64),font=f)
    f=nunito(40,'SemiBold')
    return c
def frame_phone(canvas,scene,top=760):
    pw=1100; ph=round(pw*2.1727); x=(SW-pw)//2
    sh=Image.new('RGBA',(SW,SH),(0,0,0,0)); ImageDraw.Draw(sh).rounded_rectangle((x+10,top+30,x+pw+10,top+ph+30),radius=130,fill=(80,50,40,90))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(30)))
    d=ImageDraw.Draw(canvas); d.rounded_rectangle((x,top,x+pw,top+ph),radius=130,fill=(40,32,28,255))
    b=26; sw,shh=pw-2*b,ph-2*b; scr=scene.convert('RGB').resize((sw,shh),Image.LANCZOS)
    m=Image.new('L',(sw,shh),0); ImageDraw.Draw(m).rounded_rectangle((0,0,sw-1,shh-1),radius=106,fill=255)
    canvas.paste(scr,(x+b,top+b),m)
    d.rounded_rectangle((SW//2-120,top+b+22,SW//2+120,top+b+82),radius=30,fill=(20,16,14,255))   # «остров»
def slide(title,sub,bgcol,scene=None,art=None):
    c=Image.new('RGBA',(SW,SH),bgcol+(255,))
    if art is not None: c.alpha_composite(art)
    d=ImageDraw.Draw(c)
    y=150
    for line in title.split('\n'):
        f=nunito(118); tw=d.textlength(line,font=f); d.text(((SW-tw)/2,y),line,fill=(74,52,40),font=f); y+=140
    f=nunito(54,'SemiBold'); y+=10
    for line in sub.split('\n'):
        tw=d.textlength(line,font=f); d.text(((SW-tw)/2,y),line,fill=(140,104,86),font=f); y+=72
    if scene is not None: frame_phone(c,scene)
    return c.convert('RGB')
slides=[
 ('Плюшевый мишка\nоживает','Дышит, моргает и отвечает\nна каждое касание',(255,236,228),nursery([('boy_laugh_big.png',0.88,SW/2)]),None),
 ('Растёт вместе\nс тобой','От малыша до взрослого —\n5 стадий роста',(255,246,238),None,growth()),
 ('32 эмоции —\nживой характер','Радуется, удивляется,\nгрустит и любит',(255,246,238),None,emotions()),
 ('Корми любимыми\nблюдами','Готовь вместе на кухне:\n10 блюд из продуктов',(236,244,230),kitchen(),None),
 ('Купай\nи ухаживай','Пена, пузыри и чистый,\nдовольный мишка',(228,240,250),bath(),None),
 ('Мальчик\nили девочка','Выбери своего друга\nи обустрой его комнату',(250,232,238),nursery([('boy_happy.png',0.80,SW*0.30),('girl_happy.png',0.80,SW*0.72)]),None),
]
outs=[]
for i,(t,s_,bgc,sc,art) in enumerate(slides,1):
    im=slide(t,s_,bgc,sc,art); im.save(O+'shot_%d.png'%i); outs.append(im)
# лист для заказчика
TW=420; th=round(SH*TW/SW)
sheet=Image.new('RGB',(40+3*(TW+30)+10,150+2*(th+60)),(246,242,236)); d=ImageDraw.Draw(sheet)
d.text((40,20),'Макет · скриншоты для App Store и Google Play',fill=(40,30,25),font=nunito(36))
d.text((40,72),'6 кадров по важности: первые 3 видны прямо в поиске. Ниже — 1-й кадр по-китайски (текст — на вычитку носителю).',fill=(110,95,90),font=nunito(22,'SemiBold'))
for i,im in enumerate(outs):
    r_,q=divmod(i,3); x=40+q*(TW+30); y=130+r_*(th+60)
    d.text((x,y),'%d'%(i+1),fill=(200,90,60),font=nunito(30))
    sheet.paste(im.resize((TW,th),Image.LANCZOS),(x,y+38))
sheet.save(R+'docs/store-screens-mock.jpg',quality=88); print(sheet.size)
# --- китайский вариант 1-го кадра (черновик, на вычитку носителю)
ZH='/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc'
def slide_zh(title,sub,bgcol,scene):
    c=Image.new('RGBA',(SW,SH),bgcol+(255,)); d=ImageDraw.Draw(c); y=160
    for line in title.split('\n'):
        f=ImageFont.truetype(ZH,124); tw=d.textlength(line,font=f); d.text(((SW-tw)/2,y),line,fill=(74,52,40),font=f,stroke_width=2,stroke_fill=(74,52,40)); y+=150
    f=ImageFont.truetype(ZH,56); y+=10
    for line in sub.split('\n'):
        tw=d.textlength(line,font=f); d.text(((SW-tw)/2,y),line,fill=(140,104,86),font=f); y+=76
    frame_phone(c,scene); return c.convert('RGB')
zh=slide_zh('毛绒小熊\n活过来了','会呼吸、会眨眼\n回应你的每一次触摸',(255,236,228),nursery([('boy_laugh_big.png',0.88,SW/2)]))
zh.save(O+'shot_1_zh.png')
TW=420; th=round(SH*TW/SW)
sheet=Image.open(R+'docs/store-screens-mock.jpg').convert('RGB')
big=Image.new('RGB',(sheet.width,sheet.height+th+90),(246,242,236)); big.paste(sheet,(0,0)); d=ImageDraw.Draw(big)
y=sheet.height+10
d.text((40,y),'1 · по-китайски (zh-Hans)',fill=(200,90,60),font=nunito(30)); big.paste(zh.resize((TW,th),Image.LANCZOS),(40,y+40))
d.text((40+TW+40,y+60),'Китай: отдельный набор с китайскими подписями (zh-Hans);',fill=(60,50,45),font=nunito(26,'SemiBold'))
d.text((40+TW+40,y+100),'для Тайваня и Гонконга — традиционные иероглифы (zh-Hant).',fill=(60,50,45),font=nunito(26,'SemiBold'))
d.text((40+TW+40,y+140),'Тексты — только после вычитки носителем языка.',fill=(60,50,45),font=nunito(26,'SemiBold'))
big.save(R+'docs/store-screens-mock.jpg',quality=88); print('итог',big.size)
