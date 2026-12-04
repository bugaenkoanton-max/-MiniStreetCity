"""Author the three shirt prints in cylindrical garment coordinates (front at U=.5)."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont


def paint_shirt(name, target):
    w, h = 1024, 512
    y, x = np.mgrid[:h, :w]
    u, v = x/w, 1-y/h
    cloth = {'danya': (232, 232, 226), 'roma': (33, 34, 36), 'tolik': (86, 85, 89)}[name]
    noise = np.random.default_rng(23).normal(0, 1.6, (h, w))
    twill = 1.5 * np.cos(x*np.pi/2) * np.sin((y + x%2)*np.pi/2)
    rgb = np.broadcast_to(cloth, (h,w,3)).copy()
    if name == 'tolik':
        side = abs(u-.5)
        insert = abs(side - (.210 + .031*np.cos(v*4))) < (.020 + .027*(1-v))
        rgb[insert] = (212, 210, 191)
    ink = Image.fromarray(rgb.astype('uint8'))
    d = ImageDraw.Draw(ink)
    if name == 'danya':
        # Re-letter the two words and checkerboard on the white tee.
        for row in range(6):
            for col in range(8):
                if (row + col) % 2 == 0:
                    xx, yy = 409+col*26, 88+row*29
                    d.rectangle((xx,yy,xx+25,yy+28), fill=(38,41,44))
        for label,yy in [('COOL',122),('VIBES',168)]:
            font = ImageFont.truetype('DejaVuSansCondensed-Bold.ttf', 49)
            d.text((514,yy+4),label,font=font,fill='#356783',anchor='mt',stroke_width=4,stroke_fill='#253337')
            d.text((512,yy),label,font=font,fill='#93d0e3',anchor='mt',stroke_width=1,stroke_fill='#dbedef')
    elif name == 'roma':
        # Broken screen-printed brushwork on the lower front of the black tee.
        rng = np.random.default_rng(903)
        for loop in range(9):
            phase = rng.uniform(0,6.28)
            t = np.linspace(-1,1,130)
            line = np.array([532+69*np.sin(t*2.7+phase)+31*t, 321+58*t+28*np.sin(t*4+phase)]).T
            for a,b in zip(line[:-1],line[1:]):
                if rng.random() > .23:
                    shade=int(rng.uniform(75,154))
                    d.line([tuple(a),tuple(b)],fill=(shade,shade-2,shade-3),width=int(rng.integers(1,5)))
    data = np.asarray(ink, dtype=float) + (noise+twill)[:,:,None]
    Image.fromarray(np.clip(data,0,255).astype('uint8')).save(target,quality=91,subsampling=0)
