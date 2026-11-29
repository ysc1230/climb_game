# 사용: python3 tools/sfx/loudness.py  (play_test.gd의 volume_db를 더한 실제 들리는 크기를 낸다. 새 효과음은 여기에 맞춘다)
# 효과음 들리는 크기: BS.1770 K-가중 + 400ms 순간 음량 최대(LUFS-M 근사). 짧은 소리는 400ms 창에 0이 채워져 작게 나온다(귀의 시간 적분과 비슷).
import wave, struct, math, glob, os, re, sys
def biquad(x, b, a):
    y=[0.0]*len(x); x1=x2=y1=y2=0.0
    for i,v in enumerate(x):
        o=b[0]*v+b[1]*x1+b[2]*x2-a[1]*y1-a[2]*y2; x2,x1=x1,v; y2,y1=y1,o; y[i]=o
    return y
def kw(x, sr):
    # pyloudnorm 방식 계수(임의 표본율)
    G=3.99984385397; Q=0.7071752369554193; fc=1681.9744509555319
    A=10**(G/40); w0=2*math.pi*fc/sr; al=math.sin(w0)/(2*Q); c=math.cos(w0)
    b=[A*((A+1)+(A-1)*c+2*math.sqrt(A)*al), -2*A*((A-1)+(A+1)*c), A*((A+1)+(A-1)*c-2*math.sqrt(A)*al)]
    a=[(A+1)-(A-1)*c+2*math.sqrt(A)*al, 2*((A-1)-(A+1)*c), (A+1)-(A-1)*c-2*math.sqrt(A)*al]
    x=biquad(x,[v/a[0] for v in b],[1,a[1]/a[0],a[2]/a[0]])
    fc=38.13547087613982; Q=0.5003270373253953; w0=2*math.pi*fc/sr; al=math.sin(w0)/(2*Q); c=math.cos(w0)
    b=[(1+c)/2,-(1+c),(1+c)/2]; a=[1+al,-2*c,1-al]
    return biquad(x,[v/a[0] for v in b],[1,a[1]/a[0],a[2]/a[0]])
def lufs_m(path):
    w=wave.open(path); n=w.getnframes(); ch=w.getnchannels(); sr=w.getframerate()
    d=struct.unpack("<%dh"%(n*ch), w.readframes(n)); x=[sum(d[i*ch:(i+1)*ch])/ch/32768 for i in range(n)]
    y=kw(x,sr); win=int(sr*0.4); hop=int(sr*0.05); best=0
    sq=[v*v for v in y]+[0.0]*win
    s=sum(sq[:win]); best=s
    for i in range(hop, len(y), hop):
        s=sum(sq[i:i+win]); best=max(best,s)
    return -0.691+10*math.log10(best/win+1e-12)
vol = dict(re.findall(r'"(\w+)": (-?[\d.]+)', re.search(r'pl\.volume_db = \{(.*)\}', open("game/scenes/play_test.gd").read()).group(1)))
for f in sorted(glob.glob("game/art/sfx/*.wav")):
    k=os.path.basename(f)[:-4]; L=lufs_m(f)
    for name in [k]+(["heartbeat2"] if k=="heartbeat" else []):
        v=float(vol[name]); print("%-11s 파일 %6.1f  볼륨 %5.1f  → 들리는 크기 %6.1f" % (name, L, v, L+v))
