from pathlib import Path
from xml.sax.saxutils import escape
from datetime import date
ROOT=Path(__file__).parent

def svg(mode='light', kind='logo', weekday='Mon', day='02', month='DEC'):
    dark=mode=='dark'
    tile1,tile2=('#282736','#15151F') if dark else ('#FFFFFF','#EDEDF5')
    border='#393847' if dark else '#EEEEF6'
    p1,p2=('#7961E3','#4D36B6') if dark else ('#6450D5','#34218F')
    paper1,paper2=('#302E42','#222131') if dark else ('#FFFFFF','#F8F8FC')
    fold1,fold2=('#7162A4','#3B355D') if dark else ('#E5E3F4','#C9C6E7')
    ink='#F7F7FC' if dark else '#18243A'; secondary='#AAA6C2' if dark else '#788092'
    ring1,ring2=('#E8E4F9','#A9A0D0') if dark else ('#FFFFFF','#D5D3EB')
    bolt='#E9E5FF' if dark else '#36238F'
    def grad(i,a,b): return f'<linearGradient id="{i}" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'
    defs=''.join(grad(*x) for x in [('tile',tile1,tile2),('purple',p1,p2),('paper',paper1,paper2),('fold',fold1,fold2),('ring',ring1,ring2)])
    defs+='''<filter id="shadow" x="-30%" y="-30%" width="160%" height="180%" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="17"/></filter><filter id="smallshadow" x="-30%" y="-30%" width="160%" height="180%" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="10"/></filter>'''
    def lightning(fill,transform=''):
        return f'<path transform="{transform}" fill="{fill}" d="M -8 -106 L 39 -106 Q 49 -106 44 -96 L 8 -26 L 53 -26 Q 66 -26 58 -15 L -40 106 Q -48 116 -44 102 L -16 18 L -58 18 Q -68 18 -62 9 L -18 -100 Q -15 -106 -8 -106 Z"/>'
    # same upright, rounded calendar and folded lower-right page in both appearances
    if kind=='logo':
        body=f'''<rect x="257" y="313" width="510" height="425" rx="76" fill="#201751" opacity=".09" filter="url(#smallshadow)" transform="translate(0 7)"/>
        <rect x="257" y="305" width="510" height="425" rx="76" fill="url(#purple)"/>
        <path d="M 305 408 Q 305 397 318 397 H 705 Q 720 397 720 413 V 621 Q 720 641 700 644 H 667 Q 635 644 635 678 V 681 Q 635 688 624 688 H 347 Q 305 688 305 646 Z" fill="url(#paper)"/>
        <path d="M 635 688 V 670 Q 635 627 678 627 H 720 L 658 688 Z" fill="{p2}" opacity=".95"/>
        <path d="M 635 688 L 720 627 Q 716 658 690 679 Q 666 701 635 688" fill="{p1}" opacity=".7"/>
        <rect x="369" y="246" width="62" height="108" rx="31" fill="{p2}" opacity=".35" transform="translate(0 5)"/><rect x="593" y="246" width="62" height="108" rx="31" fill="{p2}" opacity=".35" transform="translate(0 5)"/>
        <rect x="369" y="246" width="62" height="100" rx="31" fill="url(#purple)"/><rect x="593" y="246" width="62" height="100" rx="31" fill="url(#purple)"/>
        {lightning(bolt,'translate(512 542) scale(.98)')}'''
    else:
        body=f'''<rect x="169" y="216" width="686" height="655" rx="106" fill="#271956" opacity=".15" filter="url(#smallshadow)" transform="translate(0 10)"/>
        <path d="M 275 214 H 749 Q 855 214 855 320 V 738 Q 855 866 729 866 H 275 Q 169 866 169 760 V 320 Q 169 214 275 214 Z" fill="url(#paper)"/>
        <path d="M 275 214 H 749 Q 855 214 855 320 V 454 H 169 V 320 Q 169 214 275 214 Z" fill="url(#purple)"/>
        <path d="M 727 866 Q 744 849 744 822 V 796 Q 744 757 784 757 H 809 Q 837 757 855 738 Q 851 855 727 866 Z" fill="url(#fold)"/>
        <rect x="309" y="159" width="56" height="128" rx="28" fill="{p2}" opacity=".45" transform="translate(0 7)"/><rect x="659" y="159" width="56" height="128" rx="28" fill="{p2}" opacity=".45" transform="translate(0 7)"/>
        <rect x="309" y="159" width="56" height="120" rx="28" fill="url(#ring)"/><rect x="659" y="159" width="56" height="120" rx="28" fill="url(#ring)"/>
        {lightning('#FFFFFF','translate(400 361) scale(.48)')}
        <g font-family="Inter, Arial, sans-serif" font-weight="700" text-anchor="middle"><text id="weekday" x="548" y="394" font-size="96" fill="#FFFFFF">{escape(weekday)}</text><text id="day" x="512" y="690" font-size="234" letter-spacing="-9" fill="{ink}">{escape(day)}</text><text id="month" x="512" y="795" font-size="82" fill="{secondary}">{escape(month)}</text></g>'''
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024" role="img" aria-label="Calendar Desk {mode} {kind}"><defs>{defs}</defs><rect x="88" y="96" width="848" height="848" rx="212" fill="{'#000000' if dark else '#4B3C91'}" opacity="{'.20' if dark else '.13'}" filter="url(#shadow)" transform="translate(0 12)"/><rect x="88" y="88" width="848" height="848" rx="212" fill="url(#tile)" stroke="{border}" stroke-width="2"/>{body}</svg>'''

if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser();p.add_argument('--date',default='2026-12-02');p.add_argument('--out',type=Path,default=ROOT/'svg');a=p.parse_args();d=date.fromisoformat(a.date);a.out.mkdir(parents=True,exist_ok=True)
    for mode in ['light','dark']:
        for kind in ['logo','date']:
            (a.out/f'calendar-desk-{mode}-{kind}.svg').write_text(svg(mode,kind,d.strftime('%a'),d.strftime('%d'),d.strftime('%b').upper()))
