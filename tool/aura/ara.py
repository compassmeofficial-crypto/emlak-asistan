"""Ara kare: iki kare arasına RIFE ile kare üretir. ara(dizi, kat) -> kat katı akıcı dizi"""
import subprocess,tempfile,os
from PIL import Image
R='/home/claude/tools/rife/x/rife-ncnn-vulkan-20221029-ubuntu'
def ara(kareler,kat):
    with tempfile.TemporaryDirectory() as t:
        os.mkdir(t+'/a'); os.mkdir(t+'/b')
        for i,k in enumerate(kareler):
            b=Image.new('RGB',(512,640),k.getpixel((3,3))); b.paste(k,(16,0)); b.save(f'{t}/a/{i:05d}.png')
        n=len(kareler)*kat
        subprocess.run([R+'/rife-ncnn-vulkan','-i',t+'/a','-o',t+'/b','-m',R+'/rife-v4.6','-n',str(n),'-g','-1'],stderr=subprocess.DEVNULL,check=True)
        c=[Image.open(f'{t}/b/{i+1:08d}.png').convert('RGB').crop((16,0,496,640)) for i in range(n)]
    return c[:n-kat+1]
