from pathlib import Path
import hashlib,json
ROOT=Path(__file__).resolve().parents[2]
def build():
 p=[]
 def add(id,room,kind,x,z,size,yaw=0):p.append(dict(id=id,room=room,kind=kind,position=[x,3.4,z],size=size,yaw=yaw))
 add('UpperSecondaryBed','upper.bedroom_b','bed',-6.5,-5.45,[1.5,1.12,2.2])
 add('UpperSecondaryNight','upper.bedroom_b','night',-7.55,-6.15,[.48,.58,.48])
 add('UpperSecondaryWardrobe','upper.bedroom_b','wardrobe',-4.5,-3.25,[1.8,2.2,.56],180)
 add('UpperSecondaryDesk','upper.bedroom_b','desk',-3.5,-6.30,[1.2,.8,.56])
 add('UpperPublicTub','upper.bath','tub',-6.65,-9.9,[1.9,.68,.85])
 add('UpperPublicVanity','upper.bath','vanity',-3.9,-10.12,[1.1,2.0,.55])
 add('UpperPublicToilet','upper.bath','toilet',-7.25,-7.45,[.56,.84,.80],180)
 add('UpperMasterBed','upper.master','bed',-6.15,-1.25,[1.8,1.12,2.3])
 add('UpperMasterNightL','upper.master','night',-7.5,-2.15,[.5,.58,.5])
 add('UpperMasterNightR','upper.master','night',-4.8,-2.15,[.5,.58,.5])
 add('UpperMasterDresser','upper.master','dresser',-3.45,-2.3,[1.4,.9,.55])
 add('UpperClosetWest','upper.closet','wardrobe',-7.5,3.65,[1.8,2.25,.6],90)
 add('UpperClosetEast','upper.closet','wardrobe',-4.5,3.65,[1.8,2.25,.6],-90)
 add('UpperMasterTub','upper.master_bath','tub',-2.65,4.4,[1.9,.68,.85])
 add('UpperMasterVanity','upper.master_bath','vanity',-.48,3.6,[1.1,2.0,.55],-90)
 add('UpperMasterToilet','upper.master_bath','toilet',-3.45,2.95,[.56,.84,.80],90)
 add('UpperFamilySofa','upper.lounge','sofa',5.4,1.5,[2.1,.94,.85],-90)
 add('UpperFamilyTable','upper.lounge','table',3.7,.5,[1.2,.44,.60])
 add('UpperFamilyMedia','upper.lounge','media',4.2,-2.4,[2.4,1.65,.45])
 add('UpperHallConsole','upper.west_hall','table',-.35,-6.3,[.4,.8,1.0])
 paths=['data/levels/villa_full_m1.json','data/levels/villa_basement_m1.json','data/levels/villa_west_furniture_m1.json']
 return dict(version=1,stage='m1_upper_furniture_1',base_sha256={x:hashlib.sha256((ROOT/x).read_bytes()).hexdigest() for x in paths},props=p)
if __name__=='__main__':(ROOT/'data/levels/villa_upper_furniture_m1.json').write_text(json.dumps(build(),indent=2)+'\n')
