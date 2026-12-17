"""Original instrumental loops and action sounds for 星穗镇.
Requires Python 3.10+ and NumPy. No soundfonts or sampled recordings.
A bar is a compound phrase of six eighth notes. Decay tails wrap round the
loop before mastering, so the first downbeat always has a natural pickup.
"""
from __future__ import annotations

from dataclasses import dataclass
import argparse
import functools
import math
from pathlib import Path
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/audio/seasons"
HZ = 32000
TAU = 2 * np.pi
NAMES = ("c", "cs", "d", "ds", "e", "f", "fs", "g", "gs", "a", "as", "b")


def midi(name):
    if type(name) is int:
        return name
    return (int(name[-1])+1)*12 + NAMES.index(name[:-1])


def freq(name):
    return 440 * 2**((midi(name)-69)/12)


def rise(t, sec):
    return 1-np.exp(-t/sec)


def decay(x):
    return np.exp(-np.maximum(0., x))


def harmonic(t, f, multipliers, amps):
    y = np.zeros_like(t)
    for a, k in zip(amps, multipliers):
        if k*f < HZ*.45:
            y += a*np.sin(TAU*f*k*t)
    return y


@functools.lru_cache(maxsize=512)
def note(instrument, key, gate=1.0):
    f = freq(key)
    rng = np.random.default_rng(int(f*7919) % 1000000)
    tail = {"glass":2.56, "felt":1.11, "swell":1.82, "pick":.63, "reed":.4, "wood":.59, "bass":.39}.get(instrument, .88)
    t = np.arange(round((gate+tail)*HZ), dtype=np.float64)/HZ
    g = np.maximum(0,t-gate)
    if instrument=="felt":
        y=np.zeros_like(t)
        # Delicately detuned paired strings; hammer noise is strongest
        # on the first few milliseconds of the attack.
        for partial, amp in enumerate([1,.508,.186,.12,.052,.034,.016,.012],1):
            pitch=f*partial*np.sqrt(1+partial**2*.000191)
            if pitch>HZ*.442:continue
            struck = np.sin(TAU*pitch*t) + .707*np.sin(TAU*pitch*1.00121*t)
            y+=struck*(amp*.611)*np.exp(-t*(.638+partial*.365+f*.00061))
        y+=rng.normal(0,.026,len(t))*np.exp(-t*95)
        y*=rise(t,.005)*decay(g/.197)
    elif instrument=="glass":
        y=harmonic(t,f,[1,1.002,2.011,4.037,5.38],[1,.27,.22,.051,.021])
        y*=rise(t,.0028)*np.exp(-t*(1.19+f*.00052))*decay(g/.626)
    elif instrument=="swell":
        y=np.zeros_like(t)
        for detune in [.996,1.,1.0028]:
            wiggle=t+np.sin(t*TAU*.351)*.000409
            y+=harmonic(wiggle,f*detune,[1,2,3,4,5],[.362,.143,.051,.024,.013])
        y*=rise(t,.243)*decay(g/.399)*(.89+.122*np.sin(12*t))
    elif instrument=="pick":
        y=np.zeros_like(t)
        for p in range(1,12):
            if f*p>HZ*.4:break
            a=math.sin(.639*p)*1.43/(p**1.14)
            y+=a*np.sin(TAU*p*f*t+.051*np.sin(t*25))*np.exp(-t*(1.78+.534*p))
        y+=.073*np.sin(TAU*(1171+np.sin(t*35)*63)*t)*np.exp(-t*61)
        y*=rise(t,.0017)*decay(g/.108)
    elif instrument=="wood":
        y=harmonic(t,f,[1,4.04,8.76],[1,.159,.031])
        y*=rise(t,.0016)*np.exp(-t*5.3)*decay(g/.104)
    elif instrument=="reed":
        phi=TAU*f*t + .28*np.sin(31.6*t)*rise(t,.23) - .467*rise(t,.027)
        y=.935*np.sin(phi)+.109*np.sin(phi*2)+.082*np.sin(phi*3)
        air=rng.normal(0,.031,len(t))
        y+=np.convolve(air,np.ones(9)/9,mode="same")
        y*=rise(t,.041)*decay(g/.079)*(.92+.052*np.sin(t*30.81))
    elif instrument=="bass":
        y=harmonic(t,f,[1,2,3],[.93,.35,.117])
        y+=.16*np.sin(TAU*4*f*t)*np.exp(-t*18)
        y*=rise(t,.012)*np.exp(-t*.922)*decay(g/.076)
    else:
        raise ValueError(instrument)
    y[-480:]*=np.linspace(1,0,480)
    return y.astype(np.float32)


def noise(t, seed, cutoff=1200, high=False):
    rng=np.random.default_rng(seed)
    white=rng.normal(0,1,len(t))
    n=max(3,int(HZ/cutoff))
    filt=np.hanning(n)
    low=np.convolve(white,filt/np.sqrt(np.sum(filt**2)),mode='same')
    return white-low*.51 if high else low


class Bus:
    def __init__(self, length, seed=607):
        self.buf=np.zeros((int(round(HZ*length)),2),np.float32)
        self.rng=np.random.default_rng(seed)

    def mix(self, at, wave, amount=1., pan=0.):
        n=len(self.buf)
        pos=round(HZ*at)%n
        ang=math.pi*.25*(1+pan)
        stereo=wave[:,None]*np.asarray([math.cos(ang),math.sin(ang)],dtype=np.float32)*amount
        while len(stereo):
            count=min(len(stereo),n-pos)
            self.buf[pos:pos+count]+=stereo[:count]
            stereo=stereo[count:]
            pos=0

    def play(self, at, key, instrument, level, seconds=1., pan=0.):
        self.mix(at,note(instrument,midi(key),round(seconds,3)),level,pan)

    def echo(self, deep=.12):
        b=self.buf.copy()
        for k in range(18):
            n=int((.034+.0167*k+.0029*k**1.42)*HZ)
            d=deep*np.exp(-.146*k)
            self.buf+=np.roll(b[:,::-1] if k%3 else b,n,axis=0)*d

    def save(self, title, db=-18., loop=True):
        # Smooth saturation with room for the existing crossfade mixer.
        a=self.buf.astype(np.float64)
        a-=a.mean(axis=0)
        rms=np.sqrt((a*a).mean())
        a*=10**(db/20)/rms
        a=.877*np.tanh(a/.877)
        if not loop:
            a[:64]*=np.linspace(0,1,64)[:,None]
            a[-1536:]*=np.linspace(1,0,1536)[:,None]
        data=np.round(a*32767).astype("<i2")
        OUTPUT=OUT/(title+".wav")
        OUT.mkdir(exist_ok=True,parents=True)
        with wave.open(str(OUTPUT),"wb") as h:
            h.setparams((2,2,HZ,0,"NONE","not compressed"))
            h.writeframes(data.tobytes())
        print(f"{title:<18} {len(a)/HZ:6.2f}s    rms {20*np.log10(np.sqrt((a*a).mean())):6.2f}dB    peak {abs(a).max():.3f}",flush=True)


def drum(mode, seed):
    t=np.arange(HZ*.63)/HZ
    if mode=="brush":
        y=noise(t,seed,5100,True)*rise(t,.004)*np.exp(-t*26.)
    elif mode=="step":
        y=np.sin(2*np.pi*(t*67+1.8*(1.-np.exp(-t*48))))*np.exp(-t*12)
    elif mode=="frame":
        y=(np.sin(TAU*t*181.)+np.sin(TAU*t*263.)*.44+.461*noise(t,seed,1450))*np.exp(-t*24)
    return y*rise(t,.001)


# Chord voicings keep the melody away from the moving inner voice.
HARMONY={
    'D':('d2','fs3','a3','d4','e4'), 'G':('g2','g3','b3','d4','a4'),
    'A':('a2','e3','a3','cs4','e4'), 'Bm':('b2','fs3','b3','d4','fs4'),
    'Em':('e2','g3','b3','d4','fs4'), 'Fsm':('fs2','a3','cs4','e4','fs4'),
    'Gm':('g2','g3','as3','d4','g4'), 'C':('c3','g3','c4','e4','g4'),
    'Am':('a2','a3','c4','e4','g4'), 'F':('f2','a3','c4','e4','f4'),
    'Dm':('d2','f3','a3','d4','f4'), 'Bb':('as2','f3','as3','d4','f4'),
    'E':('e2','gs3','b3','d4','e4'), 'B':('b2','fs3','a3','ds4','fs4'),
    'Esus':('e2','a3','b3','d4','e4'), 'Asus':('a2','e3','g3','b3','d4'),
}


@dataclass
class Tune:
    bpm:int
    chords:str
    melody:tuple
    lead:str
    second:str
    comp:str
    pulse:float
    transpose:int=0


# Original themes. Minus signs extend a note and dots mark deliberate rests.
MUSIC={
    'afterglow':Tune(67,"D Fsm G A Bm Fsm Em Asus G D Em A Bm G Em A",(
        '. a4 d5 - e5 fs5','e5 - cs5 - a4 .','b4 d5 - a4 - g4','e4 - - . e4 fs4',
        'b4 - d5 cs5 b4 -','a4 - - fs4 e4 .','g4 b4 - a4 - fs4','e4 - - - . .',
        'd5 - b4 - a4 b4','fs4 - . a4 d5 e5','fs5 - e5 - d5 b4','cs5 - - a4 . .',
        'b4 cs5 d5 fs5 - e5','d5 - b4 a4 - g4','fs4 g4 b4 e4 - -','a4 - - . . .'),
        'felt','felt','felt',0.),
    'tide':Tune(94,"D A Bm G D Fsm Em A G A Fsm Bm G D Em A",(
        'a4 d5 - a4 fs4 e4','cs5 - a4 - . e4','fs4 b4 - d5 cs5 b4','a4 - g4 - . .',
        'a4 d5 e5 fs5 - d5','cs5 - a4 . fs4 a4','b4 - g4 fs4 g4 b4','a4 - - - . .',
        'b4 d5 g5 - fs5 e5','e5 cs5 - a4 - .','a4 cs5 e5 fs5 - e5','d5 - - b4 cs5 d5',
        'b4 - - d5 b4 g4','a4 - fs4 . . a4','g4 fs4 e4 b4 a4 g4','e4 - a4 - . .'),
        'reed','wood','pick',.83),
    'wildflowers':Tune(87,"C G Am Em F C Dm G Am G F C Dm Am F G",(
        'g4 - c5 b4 c5 -','d5 - b4 - . g4','e5 d5 - c5 a4 .','g4 - b4 - . .',
        'a4 - g4 a4 c5 d5','e5 - - g4 . .','a4 c5 - f5 e5 d5','b4 - d5 - . .',
        'e5 c5 a4 . g4 a4','b4 - d5 g5 - .','f5 - c5 a4 g4 -','e4 g4 c5 - . .',
        'a4 - a4 f4 - a4','c5 b4 a4 e4 - .','f4 a4 c5 - a4 g4','b4 - g4 - . .'),
        'pick','reed','felt',.57,2),
    'chestnut':Tune(78,"Am F C G Am F Dm E F C G Am Bb F Esus E",(
        'a4 - c5 b4 - a4','g4 a4 f4 - . e4','g4 - e4 c4 - e4','d4 - - b3 d4 g4',
        'e4 a4 c5 - e5 -','c5 - - a4 g4 f4','a4 - d5 - c5 a4','b4 - gs4 - . .',
        'c5 - d5 e5 c5 a4','g4 - e4 g4 - .','b4 - d5 b4 a4 g4','a4 - - - . .',
        'as4 d5 - f5 - d5','c5 - a4 - g4 f4','e4 - b4 a4 - .','gs4 - - e4 . .'),
        'wood','felt','pick',.443),
    'frost':Tune(58,"G D Em B C G Am D Em G C D Bm Em Am D",(
        '. d5 - - b4 .','a4 - - . fs4 a4','g4 - b4 d5 - .','ds5 - - - . .',
        '. e5 g5 - e5 .','d5 - b4 a4 g4 -','c5 - a4 - e4 g4','fs4 - - - . .',
        'b4 - - e5 - d5','g5 - - a4 b4 -','g4 c5 e5 - d5 c5','a4 - - - . .',
        '. fs4 - b4 a4 fs4','g4 - e4 b4 - .','a4 - - c5 - a4','d5 - - - . .'),
        'glass','felt','felt',0.,-2),
    'lanterns':Tune(107,"D G D A Bm Em G A D G Fsm Bm G Em Asus A",(
        'd5 fs5 a5 fs5 d5 -','b4 g4 - a4 b4 -','a4 - fs4 g4 a4 d5','cs5 - e5 - . .',
        'd5 - b4 d5 fs5 -','g5 - e5 b4 - a4','g4 b4 d5 - b4 e5','cs5 - - a4 . .',
        'a4 fs5 e5 d5 a4 fs4','g4 - b4 d5 a4 g4','fs4 a4 cs5 e5 - .','b4 d5 - fs5 e5 d5',
        'b4 - d5 b4 a4 g4','e4 g4 b4 - d5 e5','d5 - b4 - a4 g4','e4 - a4 - . .'),
        'wood','reed','pick',1.08),
    'caverns':Tune(54,"Em Em C Am Em G D B Em C G Am F Dm Esus B",(
        'e5 - - . . .','. . b4 - g4 -','e4 - - . c5 -','. a4 - - . .',
        'b4 - - . e5 -','d5 - - . . .','. a4 - fs4 - .','ds4 - - - . .',
        '. . . g4 b4 -','c5 - g4 . e4 .','. d4 - b4 - .','a4 - - . . .',
        'f4 - - . e4 f4','d4 - - a4 - .','b4 - - . . a4','fs4 - - . . .'),
        'glass','wood','swell',.09,-2)
}


def render_loop(name, theme):
    tick=30/theme.bpm
    score=Bus(32*6*tick)
    rng=score.rng
    for j in range(32):
        verse=j//16
        offset=j*6*tick
        chord=[midi(n)+theme.transpose for n in HARMONY[theme.chords.split()[j%16]]]
        secret=name=='caverns'
        chord_bass=chord[0]
        if secret:
            for k in [0,1,3]:
                score.play(offset,chord[k],'swell',.123,tick*5.44,[-.23,.43,0,.26][k])
            for i in [1,4]:
                score.play(offset+i*tick,chord[2+i%3]-12,'wood',.115,tick*1.55,-.45)
        else:
            for k in [1,2,3]:
                score.play(offset-.027*int(k==1),chord[k],'swell',.072 if verse else .043,tick*5.18,-.227+.228*(k-1))
            score.play(offset,chord_bass,'bass',.263,tick*(3.03 if verse else 3.94))
            if j%4!=3:
                score.play(offset+tick*3.,chord_bass+7 if j%2 else chord_bass+12,'bass',.142,tick*1.88)
            pattern=([0,2,3,4,3,2] if j%2==0 else [0,1,3,2,4,3]) if verse else [0,2,3,1,2,3]
            for i,k in enumerate(pattern):
                if i==5 and j%4==3:continue
                key=chord[k]+(12 if k==0 else 0)
                score.play(offset+i*tick+rng.uniform(-.014,.015),key,theme.comp,.201 if i in [0,3] else .135,tick*1.72,-.43)
            if verse:
                for i in (1,4):
                    score.play(offset+i*tick+.03,chord[1+i%3]+12,'pick',.062,tick*1.413,.44)
        tokens=theme.melody[j%16].split()
        assert len(tokens)==6
        for i,token in enumerate(tokens):
            if token in ['-','.']:continue
            length=1
            while i+length<len(tokens) and tokens[i+length]=='-':length+=1
            instrument=theme.lead if not verse else theme.second
            pitch=midi(token)+theme.transpose
            score.play(offset+i*tick+rng.uniform(-.012,.012),pitch,instrument,.413*(1 if i%3==0 else .829),tick*(length-.118),.13)
            if (verse and i in [0,3] and not secret) or (name=="frost" and verse):
                score.play(offset+i*tick+.015,pitch+12,"glass",.053,tick*1.1,.387)
        if theme.pulse and not secret:
            for i in range(6):
                if i in [0,3]:
                    score.mix(offset+i*tick,drum("step",j),theme.pulse*(.137 if i==0 else .092))
                if i==3:score.mix(offset+i*tick,drum("frame",j),theme.pulse*.099,-.33)
                score.mix(offset+i*tick+rng.uniform(.011,.033),drum("brush",j*6+i),theme.pulse*(.031 if i%3 else .022),.33)
    score.echo(.24 if name=='caverns' else .133)
    score.save(name,-19.3 if name=='caverns' else -17.4)


def render_foley():
    """Short physical transients. Nothing here uses the looping music bus."""
    def fx(name, length, hits, seed=423, db=-14.7):
        bus=Bus(length,seed)
        for j,(when,mode,amount,rate) in enumerate(hits):
            t=np.arange(round((length-when)*HZ))/HZ
            a=rise(t,.0019)
            f=float(rate)
            if mode=="wood":
                wave=harmonic(t,f,[1,1.62,2.47,3.7],[1,.47,.13,.091])*np.exp(-t*28)
                wave+=noise(t,seed+j,2900)*np.exp(-t*49)*.172
            elif mode=="ring":
                wave=(np.sin(TAU*f*t)*np.exp(-t*4)+.325*np.sin(TAU*f*2.047*t)*np.exp(-t*6.9))
            elif mode=="spray":
                wave=noise(t,seed+j,f)*rise(t,.054)*np.exp(-t*6.7)
            elif mode=="drop":
                wave=np.sin(TAU*f*(t+.72*t*t))*np.exp(-t*32)
            elif mode=="rustle":
                wave=noise(t,seed+j,f,True)*np.exp(-t*22)
            elif mode=="rock":
                wave=harmonic(t,f,[1,1.419,2.18,3.596],[1,.46,.31,.14])*np.exp(-t*37)
                wave+=.581*noise(t,seed+j,3310)*np.exp(-t*31)
            elif mode=="thud":
                wave=noise(t,seed+j,f)*np.exp(-t*19)
            elif mode=="whistle":
                phi=TAU*f*(t+.0013*(np.exp(-t*18)-1))+.102*np.sin(27*t)
                wave=rise(t,.036)*np.exp(-t*3.5)*(np.sin(phi)+.3*np.sin(2*phi)+.24*np.sin(1.255*phi))
            bus.mix(when,a*wave,amount,bus.rng.uniform(-.315,.315))
        bus.save(name,db,False)

    fx('handful',.55,[(0.,'thud',.83,520),(.018,'rustle',.27,4490),(.068,'wood',.28,304),
        (.132,'thud',.47,410),(.143,'wood',.26,386),(.222,'rustle',.15,6630)])
    fx('reap',.81,[(0.,'rustle',.25,4750),(.034,'spray',.23,1241),(.103,'wood',.8,438),
        (.171,'wood',.71,662),(.231,'ring',.237,883)])
    rng = np.random.default_rng(804)
    fx('watering',1.04,[(0.,'wood',.476,401),(.007,'spray',.223,2762),(.215,'spray',.187,3852),
        (.391,'spray',.109,1777)]+[(rng.uniform(.021,.631),'drop',rng.uniform(.116,.429),rng.uniform(590,2231)) for _ in range(26)])
    fx('chisel',.778,[(0.,'rock',1,427),(.003,'ring',.187,1816),(.005,'thud',.786,209),
        (.101,'rock',.478,581),(.185,'wood',.361,278),(.281,'rock',.326,827),(.311,'rock',.238,472)])
    fx('kiln',.958,[(0.,'ring',.35,997),(.043,'wood',.62,420),(.072,'thud',.687,312),
        (.124,'spray',.331,3321),(.45,'rustle',.087,1190)])
    fx('carpentry',.847,[(0.,'wood',1.11,239),(.0,'thud',.44,184),(.097,'wood',.694,369),
        (.239,'wood',.914,301),(.236,'thud',.32,165),(.31,'ring',.218,1233)])
    fx('stamp',.401,[(0.,'wood',.972,141),(.003,'wood',.538,562),(.005,'thud',.892,337),
        (.133,'wood',.243,316)])
    fx('journal',.503,[(.0,'rustle',.218,2355),(.016,'thud',.218,1817),(.055,'spray',.501,2886),
        (.136,'rustle',.191,1871),(.147,'thud',.312,903)],db=-18.7)
    fx('crystal',1.55,[(.0,'ring',.52,freq("d5")),(.069,'ring',.441,freq("a5")),
        (.168,'ring',.38,freq("e6")),(.238,'ring',.311,freq("fs6")),(.464,'ring',.202,freq("a6"))],db=-18.5)
    fx('homeward',1.85,[(.0,'whistle',.65,247),(.03,'spray',.17,570),(.226,'whistle',.433,330),
        (.368,'spray',.19,916),(.67,'ring',.21,987)],db=-17.1)
    fx('supper',1.09,[(0.,'wood',.841,377),(.005,'ring',.22,880),(.15,'wood',.414,445),
        (.161,'ring',.255,1320),(.311,'drop',.329,300),(.354,'drop',.149,611)])
    fx('soil_step',.62,[(0.,'thud',.74,509),(.041,'rustle',.173,3663),
        (.241,'thud',.557,422),(.292,'rustle',.131,2322)],db=-18.)


def render_club():
    """After school, quiet swung four. Nylon melody and felt-piano reply."""
    beat=60/92
    chart=[
        ('C','g4 a4 c5 - b4 . g4 .'), ('Am','e4 - g4 - . c5 a4 .'),
        ('Dm','f4 a4 c5 - d5 . c5 -'), ('G','b4 - - . g4 e4 d4 .'),
        ('Em','e4 . g4 b4 - . g4 b4'), ('Am','c5 - - . e5 . c5 -'),
        ('F','a4 - c5 a4 - . e4 g4'), ('G','d4 - - - . . d4 e4'),
        ('C','g4 e4 c5 - b4 . a4 g4'), ('Am','e4 . a4 c5 - . b4 a4'),
        ('Dm','f4 a4 c5 - d5 . e5 d5'), ('G','b4 - g4 - - . g4 a4'),
        ('C','c5 - . g4 . e4 g4 -'), ('F','a4 - f4 - g4 . a4 .'),
        ('Dm','d5 - - . c5 a4 g4 f4'), ('G','g4 - - . . b4 c5 d5'),
        ('F','e5 - c5 a4 . . a4 c5'), ('Em','d5 - b4 - g4 . e4 g4'),
        ('Dm','a4 . d5 . c5 a4 f4 .'), ('Am','e4 - - . g4 a4 b4 .'),
        ('F','c5 - a4 - . g4 a4 c5'), ('G','b4 - . g4 . d5 b4 g4'),
        ('C','e4 . g4 - c5 - - -'), ('G','- . . . d4 e4 g4 .'),
    ]
    score=Bus(len(chart)*4*beat,2928)
    for bar,(ch,phrase) in enumerate(chart):
        at=4*bar*beat
        low,x,y,z,high=map(midi,HARMONY[ch])
        score.play(at,low,'bass',.242,beat*1.84,.04)
        score.play(at+beat*2,low+(7 if bar%4 in [0,2] else 12),'bass',.135,beat*1.36,.05)
        for pulse in [.0,1.618,2.951]:
            for j,key in enumerate([x,y,z]):
                score.play(at+(pulse+.022*j)*beat,key,'felt' if bar<16 else 'pick',
                           .132 if pulse==.0 else .087,beat*(1.19 if pulse==.0 else .684),-.41)
        for i in range(4):
            score.mix(at+beat*i,drum("brush",i+bar*7),.019 if i%2 else .013,.34)
            if i%2:
                score.mix(at+beat*i,drum("frame",bar+i),.042,-.24)
                score.mix(at+beat*(i+.61),drum("brush",i+bar),.012,.19)
        tokens=phrase.split()
        for i,key in enumerate(tokens):
            if key in ['.','-']:continue
            hold=1
            while i+hold<len(tokens) and tokens[i+hold]=='-':hold+=1
            offset=beat*(i*.5+(i%2)*.097)+score.rng.uniform(-.009,.009)
            voice='felt' if bar>=16 or bar%4==3 else 'pick'
            score.play(at+offset,key,voice,.424 if i%2==0 else .381,
                       beat*(.674 if hold==1 else hold*.505),.167)
            if bar in [2,6,10,14,18,22] and (i==0 or hold>=2):
                score.play(at+offset+.018,midi(key)+12,'wood',.094,.61,.46)
        if bar in [1,6,12,19,21]:
            for n,key in enumerate([y,z,high]):
                score.play(at+(2.647+.418*n)*beat,key+12,'glass',.059,.398,-.323)
    score.echo(.128)
    score.save("classroom",-18.59)
    # The four table instruments share one tuning and a light stereo spread.
    for i,(name,key) in enumerate(zip(['do','mi','sol','la'],['c5','e5','g5','a5'])):
        buf=Bus(1.32)
        buf.play(.002,key,"wood",.656,.56,-.36+.24*i)
        buf.play(.006,midi(key)-12,"felt",.251,.31,-.19+.12*i)
        buf.play(.017,key,"glass",.072,.241,.16)
        buf.echo(.087)
        buf.save("echo_"+name,-15.6,False)
    final=Bus(2.81)
    for n,key in enumerate(["c4","g4","a4","c5","e5","g5","a5"]):
        final.play(.088*n,key,"wood",.32,.54,.23*n/6-.26)
        final.play(.018+.088*n,key,"felt",.225,.489,.22)
    final.echo(.151)
    final.save("encore",-15.71,False)
    foley=Bus(.35)
    for a,pitch in enumerate([202,298]):
        t=np.arange(round(HZ*.263))/HZ
        tone=harmonic(t,pitch,[1.,1.62,2.84],[1,.49,.17])*np.exp(-t*34)
        foley.mix(.013+.078*a,tone*rise(t,.001),.426-.176*a,-.06+.18*a)
    foley.save("tile_turn",-18.14,False)


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("parts",nargs="*")
    opts=parser.parse_args()
    if not opts.parts or "fx" in opts.parts:render_foley()
    if not opts.parts or "classroom" in opts.parts:render_club()
    for name,tune in MUSIC.items():
        if not opts.parts or name in opts.parts:render_loop(name,tune)


if __name__=="__main__":
    main()
