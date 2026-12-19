"""Blender 5.2 --background --factory-startup --python render_spirit_beasts.py -- OUT [model] [view]
Generate original orthographic creature sprites, 256 x 224, feet at y=180.
Coordinates: +X nose, Z up. Frames are posed in 3D before projection.
"""
import bpy
import sys
import math
from math import sin,cos,pi,sqrt
from mathutils import Vector as V, Quaternion
from pathlib import Path
from functools import lru_cache

args=sys.argv[sys.argv.index('--')+1:]
out=Path(args[0])
out.mkdir(exist_ok=True,parents=True)
models=['moon-wolf','astral-wolf','stone-bear','jade-bear','spirit-fox','nine-fox']
views={'east':-.145,'south':-pi/2,'north':pi/2}
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=2
sc.cycles.diffuse_bounces=1
sc.cycles.use_adaptive_sampling=False
sc.render.film_transparent=True
sc.render.image_settings.file_format='PNG'
sc.render.image_settings.color_mode='RGBA'
sc.render.resolution_percentage=100
sc.view_settings.view_transform='AgX'
sc.view_settings.look='AgX - Medium High Contrast'
sc.world=bpy.data.worlds.new('Cool sky')
sc.world.use_nodes=True
sc.world.node_tree.nodes['Background'].inputs[0].default_value=(0.44,0.54,0.7,1)
sc.world.node_tree.nodes['Background'].inputs[1].default_value=0.68
angle=math.radians(16)
up=V((0,sin(angle),cos(angle)))
eye=V((0,-cos(angle),sin(angle)))
unit=4.8
height=unit*224/256
def point_obj(obj,vec):
    obj.location=vec
    obj.rotation_euler=(-V(vec)).to_track_quat('-Z','Y').to_euler()
    sc.collection.objects.link(obj)
camera=bpy.data.cameras.new('Bestiary')
camera.type='ORTHO'
cam=bpy.data.objects.new('Atlas camera',camera)
point_obj(cam,eye*30)
sc.camera=cam
for name,at,strength,col in [('Sun',(4,-4,8),3.7,(1,0.88,0.71)),('Edge',(-4,3,6),4.8,(0.68,0.85,1.0)),('Fill',(0,-8,2),1.25,(0.8,0.91,1))]:
    lamp=bpy.data.lights.new(name,'SUN')
    lamp.energy=strength
    lamp.color=col
    lamp.angle=0.32
    point_obj(bpy.data.objects.new(name,lamp),V(at))
@lru_cache(None)
def material(key):
    m=bpy.data.materials.new(key)
    m.use_nodes=True
    rgb=tuple((int(key[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
    m.diffuse_color=rgb
    bs=m.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value=rgb
    bs.inputs['Roughness'].default_value=0.76
    if key.endswith('*'):
        bs.inputs['Emission Color'].default_value=rgb
        bs.inputs['Emission Strength'].default_value=1.6
    if key.endswith('+'):
        bs.inputs['Metallic'].default_value=0.53
        bs.inputs['Roughness'].default_value=0.34
    return m
def surface(points,polys,color,smooth=True):
    start=len(verts)
    verts.extend(points)
    faces.extend(tuple(start+i for i in p) for p in polys)
    mats.extend([(color,smooth)]*len(polys))
def rings(rows,color,smooth=True):
    n=len(rows[0])
    polys=[]
    for j in range(len(rows)-1):
        for i in range(n):
            a=j*n+i
            b=j*n+(i+1)%n
            polys.append((a,b,b+n,a+n))
    polys.extend([tuple(reversed(range(n))),tuple(range((len(rows)-1)*n,len(rows)*n))])
    surface([v for row in rows for v in row],polys,color,smooth)
def ball(at,r,color,rot=0,n=12,rough=False):
    at=V(at)
    q=Quaternion((0,1,0),-rot)
    rows=[]
    for j in range(n//2+1):
        t=-1.569+3.138*j/(n//2)
        row=[]
        for i in range(n):
            a=2*pi*(i+0.28*(j%2))/n
            k=1+0.12*sin(11*j+7*i) if rough else 1
            row.append(at+q@V((r[0]*cos(a)*cos(t)*k,r[1]*sin(a)*cos(t)*k,r[2]*sin(t)*k)))
        rows.append(row)
    rings(rows,color,not rough)
def line(pts,rad,color,n=8,flat=False):
    pts=list(map(V,pts))
    rows=[]
    ref=V((0,1,0))
    for j,p in enumerate(pts):
        tangent=(pts[min(j+1,len(pts)-1)]-pts[max(j-1,0)]).normalized()
        if abs(ref.dot(tangent))>0.98:ref=V((1,0,0))
        v=tangent.cross(ref).normalized()
        ref=v.cross(tangent).normalized()
        rows.append([p+rad[j]*(ref*cos(2*pi*i/n)+v*sin(2*pi*i/n)) for i in range(n)])
    rings(rows,color,not flat)
def tuft(origin,delta,size,col,n=6):
    p=V(origin)
    d=V(delta)
    line([p,p+d*0.36,p+d],[size*0.72,size,0.003],col,n,True)
def band(a,b,r,col):
    line([a,b],[r,r],col,10)
gold='e8a43d+'
lemon='ffe391*'
ink='130f24'
snow='fdf5db'
ruby='c32a37'
def make_beast(index,act,f):
    global verts,faces,mats
    verts,faces,mats=[],[],[]
    bear=index in (2,3)
    fox=index>=4
    wolf=index<2
    high=index%2
    base,dark,light,trim,gem=[
        ('537295','233555','c0e0ec','e8faff','52ecff*'),
        ('24274a','101229','5c789e','f4aa43+','87f5ff*'),
        ('815738','352429','ab7952','657077','ffac35*'),
        ('234044','1d1927','dec596','269a90+','4bfdd8*'),
        ('d94c1c','472131','ff9c32','fff3bc','5effed*'),
        ('fff3dd','53203a','fdfbf4','da2139','48f4f4*')][index]
    walk=act==1
    attack=act==2
    phase=f*pi/2
    lunge=[-0.18,0.14,0.37,0.06][f] if attack else 0
    lift=([-.16,.18,-.045,-.1][f] if attack else (-.055*cos(phase*2) if walk else .03*sin(phase)))
    stride=0.38 if walk else 0
    z=(1.03 if bear else 0.98 if wolf else 0.87)+lift
    fw=0.49
    back=-0.59
    thick=0.48 if bear else 0.32 if wolf else 0.26
    dx=lunge*0.48
    pelvis=V((back+dx,0,z-.045))
    chest=V((fw+dx,0,z+(.11 if bear else .045)))
    ball((-.03+dx,0,z),(1.00,thick,thick*1.04),base,.06)
    ball(pelvis,(thick*1.2,thick*1.1,thick*1.15),base)
    ball(chest,(thick*1.17,thick*1.16,thick*1.45),base,.22)
    belly=snow if fox else light if wolf else dark
    ball((0.05+dx,0,z-thick*.43),(.69,thick*.89,thick*.68),belly,-.08)
    # Shoulder, elbow, carpus and paw. Hind feet bend at the hock.
    for side in (-1,1):
        for front in (False,True):
            sign=side*(1 if front else -1)
            y=side*thick*.73
            root=V((fw+dx if front else back+dx,y,z))
            step=stride*sign*cos(phase) if walk else -.118*sign
            raise_foot=max(0,sign*sin(phase))*.20 if walk else 0
            if attack:
                step+=lunge*(1.15 if front else -.35)
                if front:
                    step+=[-.1,.22,.21,.08][f]*(1.4 if side==-1 else .65)
                    raise_foot=[0,.44,.17,0][f]*(1.25 if bear and side==-1 else .87)
            foot=V(((.51 if front else -.72)+step,y*1.15,.095+raise_foot))
            knee=root+V(((-.08 if front else .20)+step*.4,0,-.37+raise_foot*.42))
            ankle=foot+V((-.055 if front else -.16,0,.235 if not bear else .19))
            r=thick*(.48 if front else .55)
            ball(root.lerp(knee,.40),(r*1.34,r*1.12,r*1.85),base if front else light if bear else base,.17 if front else .5)
            line([root,knee,ankle],[r*1.2,r,r*.53],base,10)
            line([knee.lerp(ankle,.32),ankle,foot],[r*.89,r*.58,r*.52],dark,9)
            ball(foot+V((.042,0,.016)),(r*.99+.033,r*.82+.02,.11 if bear else .093),dark if not fox else trim)
            for toe in [-1,0,1]:
                p=foot+V((.116+r*.48,toe*r*.40,-.022))
                ball(p,(.073,.045,.055),dark if not bear else light,0,6)
                if bear:tuft(p,(.09,0,-.052),.027,snow)
            if high or wolf:
                band(ankle,ankle.lerp(foot,.22),r*.75,gold if high else gem)
    neck=chest+V((.31+lunge*.25,0,.36 if not bear else .19))
    line([chest,neck,neck+V((.25,0,.12))],[thick*1.18,thick*1.02,thick*.72],base,12)
    head=neck+V((.26+lunge*.25,0,.12+(.05 if fox else 0)+(.05*sin(phase) if not attack else [.05,.08,-.14,-.07][f])))
    radius=.38 if bear else .292 if wolf else .266
    k=radius/.30
    def h(x,y,z):return head+V((x,y,z))*k
    ball(head,(radius*1.1,radius,radius*1.06),base)
    ball(h(.035,0,-.10),(.275*k,.31*k,.215*k),belly if not bear else light)
    mouth=[.018,.07,.155,.06][f] if attack else .022
    ball(h(.25,0,-.155-mouth),(.215*k,.132*k,.072*k),dark,-mouth*1.5)
    if attack:ball(h(.29,0,-.136-mouth*.4),(.16*k,.12*k,.056*k),ruby)
    snout=0.405 if bear else .48
    line([h(.11,0,0),h(.28,0,-.06),h(snout,0,-.088)],[.19*k,.145*k,.085*k],light if not fox else snow,10)
    ball(h(snout,.0,-.06),(.075*k,.105*k,.069*k),ink)
    for side in (-1,1):
        if bear:
            ball(h(-.1,.224*side,.235),(.142*k,.125*k,.142*k),dark)
            ball(h(-.022,.24*side,.247),(.065*k,.092*k,.082*k),light)
        else:
            line([h(-.06,.16*side,.14),h(-.08,.208*side,.30),h(-.145,.30*side,.59 if fox else .49)],[.15*k,.106*k,.007],dark if not high else trim,8)
            tuft(h(.02,.192*side,.24),V((-.115,.095*side,.25))*k,.07*k,ruby if fox else light)
        ball(h(.204,.191*side,.049),(.082*k,.071*k,.063*k),ink)
        ball(h(.24,.223*side,.054),(.047*k,.042*k,.037*k),gem)
        line([h(.27,.16*side,.075),h(.15,.26*side,.135),h(.045,.296*side,.17)],[.021,.038,.006],trim if high else light)
        if fox:
            line([h(.28,.158*side,.016),h(.17,.254*side,-.036),h(-.012,.30*side,.005)],[.011,.032,.009],ruby)
        for j in range(4):
            tuft(h(.012,.205*side,.07-j*.06),(-.28-.03*j,side*.16,-.065-j*.035),.087*k,light if j<2 else belly)
        if attack:tuft(h(.35,.102*side,-.12),(.02,0,-.113),.023,snow)
    tuft(h(.265,0,.112),(-.17,0,.195),.053,trim if fox else gem)
    line([h(.262,0,.145),h(.238,0,.195)],[.036,.016],gem)
    # Layered ruff
    for side in [-1,1]:
        for j in range(15):
            zz=.37-j*.054
            start=neck+V((-.235+.14*sin(zz*5),side*thick*(1.14-abs(zz)*.65),zz-.19))
            tuft(start,(-.32-.09*cos(j*2.7),side*.074,.05-j*.028),(.085 if not bear else .125)*(1+.25*sin(j*1.78)),[light,base,belly][j//5])
        # Tapered locks along the flank and thigh.
        for j in range(24):
            u=(j%8)/7
            t=j//8
            start=V((.24-u*.94+dx,side*thick*(.84+.24*u),z+.11-t*.087+.04*sin(j*8)))
            tuft(start,(-.176-.058*cos(j*2.7),.043*side,-.11+.073*sin(j*.91)),.053 if not bear else .081,base if j%4 else light)
        if fox and high:
            for j in range(3):
                p=V((.18-j*.117+dx,side*thick*1.04,z+.055+.08*sin(j*1.76)))
                tuft(p,(-.12,.025*side,-.16),.037,ruby)
    for j in [-1,0,1]:
        tuft(neck+V((.065,j*thick*.51,-.14)),(-.12,j*.09,-thick*1.6),thick*.44,belly)
    ball(neck+V((.185,0,-.29)),(.085,.116,.127),gold,0,8,True)
    ball(neck+V((.25,0,-.29)),(.056,.064,.082),gem,0,8,True)
    if fox:
        # Distinct swept plumes, one socket each. The fan opens as the fox leaps.
        count=9 if high else 3
        for j in range(count):
            u=(j-(count-1)*.5)/((count-1)*.5)
            bend=u*(1.46 if high else 1.18)
            wave=sin(phase-j*.58)
            end=V((-1.12-.56*cos(bend*1.65)+.08*wave,1.94*sin(bend),1.36+1.39*cos(bend)+.063*wave))
            if not high:
                end.z-=.44
                end.y*=.67
            if act==2:end.z+=[-.1,.1,-.26,-.04][f]
            if orientation=='east':
                # Spread dexter and sinister plumes on separate arcs in profile.
                if high:
                    # Keep all nine distinct on the side as well as end views.
                    xz=[(-1.68,.37),(-1.99,.74),(-2.15,1.19),(-2.09,1.67),(-1.89,2.12),(-1.55,2.48),(-1.13,2.74),(-.65,2.86),(-.16,2.9)]
                    end.x,end.z=xz[j]
                    end.y=.055*cos(j*2.3)
                    end.z+=.066*wave+.15*lift
                    end.x+=.052*cos(j+phase)
                else:
                    end=V([(-2.0,.02,1.04),(-1.75,-.10,1.87),(-1.08,.22,2.45)][j])
                    end.z+=.113*wave
            root=pelvis+V((-.13,.14*u,.045))
            c1=root+V((-.62,u*.37,.12+.17*wave))
            c2=end+V((.15,-u*.38,-.99))
            if orientation=='east':
                c1=root+V((-.43+.29*u,u*.21,.19+.26*u+.06*wave))
                c2=end.lerp(root,.38)+V((-.12,.04*cos(j*3),-.17+.05*wave))
            path=[]
            for l in range(13):
                t=l/12
                p=root*(1-t)**3+c1*(3*t*(1-t)**2)+c2*(3*t*t*(1-t))+end*t**3
                p.y+=.078*sin(phase-j*.51+t*4)*sin(pi*t)
                path.append(p)
            widths=[.068,.087,.10,.116,.14,.155,.17,.19,.202,.191,.146,.094,.007]
            if high:widths=[r*(.675 if orientation=="east" else .89) for r in widths]
            line(path[:10],widths[:10],('d2c3e3' if j%2 else base) if high else base,10)
            line(path[9:],widths[9:],trim,10)
            band(path[8],path[8].lerp(path[9],.25),widths[8]*1.026,gold)
            for sgn in [-1,1]:
                tuft(path[8]+V((sgn*.105,0,0)),(path[11]-path[8])*.76+V((.065*sgn,0,.03)),.059,base)
    elif wolf:
        for i in range(10):
            start=chest+V((.13-i*.119,0,.36-.008*i))
            tuft(start,(-.31,0,(.59 if high else .36)-i*.024),.126,light if i%2 else base)
        for side in (-1,1):
            # swept moon horns
            pts=[h(-.08,.15*side,.22),h(-.29,.21*side,.29),h(-.48,.24*side,.49),h(-.48,.265*side,.71)]
            line(pts,[.085,.087,.052,.007],gold if high else gem,8)
            if high:
                tuft(pts[1],(-.39,.19*side,.2),.052,gold)
            for j in range(3 if high else 2):
                start=chest+V((.16-j*.145,side*thick*1.15,.06+.08*j))
                tuft(start,(-.46,side*.116,.11+j*.115),.142,gold if high else light)
                tuft(start+V((0,side*.114,0)),(-.33,side*.033,.13+j*.085),.040,gem)
        tail=[pelvis+V((-.11,0,0)),pelvis+V((-.46,.08,.094)),pelvis+V((-.82,.20*sin(phase),.32)),pelvis+V((-1.09,.29*sin(phase),.68+.13*sin(phase))),pelvis+V((-1.18,.32*sin(phase),1.13+.14*sin(phase)))]
        line(tail[:4],[.095,.19,.226,.139],base)
        line(tail[3:],[.14,.005],gem if high else light)
        for j in range(3):
            tuft(tail[j+1]+V((0,0,-.076)),(-.325,0,.06+.13*j),.137,light)
    else:
        ball(pelvis+V((-.50,0,.07)),(.2,.2,.17),dark)
        for row in range(4):
            for j in (-1,0,1):
                p=chest+V((.03-row*.36,j*.413,.57-abs(j)*.235-.044*row))
                rock=trim if high else ['505669','858486','616571'][(row+j)%3]
                ball(p,(.365,.29,.315),rock,.25,8,True)
                if j:
                    line([p+V((.196,j*.16,.178)),p+V((.03,j*.29,.064)),p+V((-.046,j*.26,-.103))],[.015,.028,.007],gem,5)
                peak=p+V((-.18,j*.10,(.97 if high else .61)*(1-row*.145)*(1-abs(j)*.31)))
                line([p,p.lerp(peak,.6),peak],[.19,.135,.006],trim if high else rock,5,True)
                if high:line([p.lerp(peak,.67),peak],[.117,.009],gem,5,True)
        if high:
            for j in range(-2,3):
                p=h(.065,.13*j,.23)
                tuft(p,(-.11,.073*j,.28-.051*abs(j)),.092,gold)
    me=bpy.data.meshes.new(models[index])
    me.from_pydata(verts,[],faces)
    keys=list(dict.fromkeys(m[0] for m in mats))
    for key in keys:me.materials.append(material(key))
    ids={key:i for i,key in enumerate(keys)}
    me.polygons.foreach_set('material_index',[ids[key] for key,smooth in mats])
    me.polygons.foreach_set('use_smooth',[smooth for key,smooth in mats])
    me.update()
    return me

def render(index,view,demo):
    global orientation
    orientation=view
    objs=[]
    rows=1 if demo else 3
    cols=3 if demo else 4
    camera.ortho_scale=cols*unit
    sc.render.resolution_x=cols*256
    sc.render.resolution_y=rows*224
    for act in range(rows):
        for f in range(cols):
            if demo:orientation=list(views)[f]
            mesh=make_beast(index,act,f if not demo else 0)
            obj=bpy.data.objects.new(models[index]+'-'+orientation+'-'+str(act*4+f),mesh)
            sc.collection.objects.link(obj)
            obj.rotation_euler.z=views[orientation]
            obj.location=V(((f-(cols-1)/2)*unit,0,0))+up*(((rows-1)/2-act)*height-unit*68/256)
            objs.append(obj)
            for x,y,z in verts:
                a=views[orientation]
                px=x*cos(a)-y*sin(a)
                py=(x*sin(a)+y*cos(a))*sin(angle)+z*cos(angle)
                if abs(px)>2.35 or py>3.32 or py<-.78:
                    raise RuntimeError(f"Outside cell: {obj.name} {px} {py}")
    sc.render.filepath=str(out/(models[index]+'-'+view+'.png'))
    bpy.ops.render.render(write_still=True)
    for obj in objs:
        me=obj.data
        bpy.data.objects.remove(obj,do_unlink=True)
        bpy.data.meshes.remove(me)
def gallery():
    global orientation
    camera.ortho_scale=13.45
    sc.render.resolution_x=1500
    sc.render.resolution_y=795
    sc.cycles.samples=20
    for i,model in enumerate(models):
        orientation='east' if i<4 else 'south'
        mesh=make_beast(i,0,0)
        obj=bpy.data.objects.new(model,mesh)
        sc.collection.objects.link(obj)
        obj.rotation_euler.z=[-.45,-.66,-pi/2][i//2]
        obj.location=V(([-4.23,0,4.27][i//2],0,0))+up*(.46-3.49*(i%2))
        if i<4:obj.scale=V((1.06,1.06,1.06))
        if i>=4:obj["tail_count"]=9 if i==5 else 3
    sc.render.filepath=str(out/'spirit-models.png')
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'spirit-models.blend'),compress=True)
    bpy.ops.render.render(write_still=True)

if len(args)>1 and args[1]=='gallery':
    gallery()
for i,key in enumerate(models):
    if len(args)>1 and args[1] not in ('all',key):continue
    for view in ([args[2]] if len(args)>2 else views):
        render(i,view,view=='demo')
