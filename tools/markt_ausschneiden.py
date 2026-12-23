import numpy as np, sys, os
from PIL import Image
from scipy import ndimage
U='/mnt/user-data/uploads/'
sheets={'traenke':'e7171fa4','essen':'0b044016','kram':'55df2120','ringe_a':'9d4ce3ad','kleidung':'c99d625e',
        'brust':'ff834718','edelsteine':'9d273d16','ringe_b':'f0f377e3','magie':'2e1dbc80'}
out='/home/claude/markt/icons'
for name,f in sheets.items():
    im=Image.open(U+f+'-image.png').convert('RGBA'); a=np.array(im)
    m=a[...,3]>40
    lab,n=ndimage.label(ndimage.binary_dilation(m,iterations=3))
    objs=ndimage.find_objects(lab)
    boxes=[]
    for i,sl in enumerate(objs):
        ys,xs=sl
        sub=m[ys,xs]&(lab[ys,xs]==i+1)
        if sub.sum()<40: continue
        boxes.append((ys.start,xs.start,ys.stop,xs.stop,i+1))
    # Reihenfolge: Zeilen, dann Spalten
    boxes.sort(key=lambda b:(round(((b[0]+b[2])/2)/ (a.shape[0]/8)),b[1]))
    for k,(y0,x0,y1,x1,li) in enumerate(boxes):
        crop=a[y0:y1,x0:x1].copy()
        crop[...,3]=np.where((lab[y0:y1,x0:x1]==li)&(crop[...,3]>40),255,0)   # harte Kante
        Image.fromarray(crop).save(f'{out}/{name}_{k:02d}.png')
    print(name,len(boxes))
