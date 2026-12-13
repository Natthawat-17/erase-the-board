-- GAME place: recreate ServerStorage.ETBAssets.ClassOutfit from the lobby pieces (same mesh ids). Made by Claude from the lobby build.
local AS=game:GetService("AssetService")
local assets=game.ServerStorage:FindFirstChild("ETBAssets") assert(assets,"ETBAssets missing")
local old=assets:FindFirstChild("ClassOutfit") if old then old:Destroy() end
local folder=Instance.new("Model") folder.Name="ClassOutfit"
local P={
{'Out_Cleaner_ArmL','rbxassetid://96143256119497',Vector3.new(0.9950,2.1200,1.1750),Vector3.new(-1.3125,2.9400,-0.0525)},
{'Out_Cleaner_ArmR','rbxassetid://123980946471043',Vector3.new(0.9950,2.1200,1.1750),Vector3.new(1.3125,2.9400,-0.0525)},
{'Out_Cleaner_Head','rbxassetid://123408001633739',Vector3.new(2.1373,1.8107,2.4786),Vector3.new(0.0000,4.9053,-0.2529)},
{'Out_Cleaner_LegL','rbxassetid://100094701244190',Vector3.new(0.9500,2.0000,1.1700),Vector3.new(-0.4800,1.0000,-0.0500)},
{'Out_Cleaner_LegR','rbxassetid://131119095575197',Vector3.new(0.9500,2.0000,1.1700),Vector3.new(0.4800,1.0000,-0.0500)},
{'Out_Cleaner_Torso','rbxassetid://75254032877411',Vector3.new(2.1144,2.7589,2.0333),Vector3.new(0.1872,2.6794,-0.1917)},
{'Out_Engineer_ArmL','rbxassetid://133357669475071',Vector3.new(0.9600,2.1000,1.1400),Vector3.new(-1.3000,2.9500,-0.0400)},
{'Out_Engineer_ArmR','rbxassetid://111621800448610',Vector3.new(0.9600,2.1000,1.1400),Vector3.new(1.3000,2.9500,-0.0400)},
{'Out_Engineer_Head','rbxassetid://108548757119448',Vector3.new(2.2411,2.2500,2.2411),Vector3.new(0.0000,5.1250,0.0000)},
{'Out_Engineer_LegL','rbxassetid://96020355316019',Vector3.new(0.9100,2.0000,1.1700),Vector3.new(-0.4650,1.0000,-0.0500)},
{'Out_Engineer_LegR','rbxassetid://121569699176594',Vector3.new(0.9100,2.0000,1.1700),Vector3.new(0.4650,1.0000,-0.0500)},
{'Out_Engineer_Torso','rbxassetid://100549407177727',Vector3.new(1.7600,2.7992,1.7700),Vector3.new(0.0000,3.1504,0.1450)},
{'Out_Engineer_Torso_Glow','rbxassetid://73818860893719',Vector3.new(0.9300,1.2000,1.6800),Vector3.new(-0.2550,3.2800,0.1350)},
{'Out_InkAlchemist_ArmL','rbxassetid://110600652740534',Vector3.new(0.9500,2.1000,1.1200),Vector3.new(-1.3000,2.9500,-0.0350)},
{'Out_InkAlchemist_ArmR','rbxassetid://105111459869089',Vector3.new(0.9500,2.1000,1.1200),Vector3.new(1.3000,2.9500,-0.0350)},
{'Out_InkAlchemist_Head','rbxassetid://120900710226091',Vector3.new(2.5000,1.6500,2.3776),Vector3.new(0.0000,4.7950,0.0000)},
{'Out_InkAlchemist_LegL','rbxassetid://73660671045928',Vector3.new(0.8900,2.0000,1.1300),Vector3.new(-0.4550,1.0000,-0.0400)},
{'Out_InkAlchemist_LegR','rbxassetid://124738167792402',Vector3.new(0.8900,2.0000,1.1300),Vector3.new(0.4550,1.0000,-0.0400)},
{'Out_InkAlchemist_Torso','rbxassetid://125790307141954',Vector3.new(2.0400,3.4242,1.8000),Vector3.new(-0.0300,2.5279,0.0000)},
{'Out_InkAlchemist_Torso_Glow','rbxassetid://95377170320618',Vector3.new(2.0400,1.1880,1.3650),Vector3.new(-0.1800,1.6260,-0.0825)},
{'Out_InkCollector_ArmL','rbxassetid://130146781272105',Vector3.new(0.9600,2.1000,1.1400),Vector3.new(-1.3000,2.9500,-0.0400)},
{'Out_InkCollector_ArmR','rbxassetid://115961613613958',Vector3.new(0.9600,2.1000,1.1400),Vector3.new(1.3000,2.9500,-0.0400)},
{'Out_InkCollector_Head','rbxassetid://97982794310260',Vector3.new(2.1270,1.8097,2.4756),Vector3.new(0.0000,4.9048,-0.2544)},
{'Out_InkCollector_LegL','rbxassetid://131630871417171',Vector3.new(0.9500,2.0000,1.1700),Vector3.new(-0.4850,1.0000,-0.0500)},
{'Out_InkCollector_LegR','rbxassetid://139877634817181',Vector3.new(0.9100,2.0000,1.1700),Vector3.new(0.4650,1.0000,-0.0500)},
{'Out_InkCollector_Torso','rbxassetid://105776351266072',Vector3.new(3.2231,4.4910,2.4018),Vector3.new(0.7316,2.2455,-0.0909)},
{'Out_InkCollector_Torso_Glow','rbxassetid://109989303605254',Vector3.new(0.8600,0.8600,0.4600),Vector3.new(0.0000,3.0000,0.8200)},
{'Out_MechaPilot_ArmL','rbxassetid://82287984580532',Vector3.new(1.0200,2.1200,1.2000),Vector3.new(-1.3000,2.9400,-0.0400)},
{'Out_MechaPilot_ArmR','rbxassetid://122577001429761',Vector3.new(1.0200,2.1200,1.2000),Vector3.new(1.3000,2.9400,-0.0400)},
{'Out_MechaPilot_Head','rbxassetid://102018633405165',Vector3.new(2.2835,2.0000,1.9435),Vector3.new(-0.0782,5.0000,0.0117)},
{'Out_MechaPilot_Head_Glow','rbxassetid://79373461526518',Vector3.new(2.1400,0.8300,1.1550),Vector3.new(0.0000,5.0350,-0.4175)},
{'Out_MechaPilot_LegL','rbxassetid://84141474446161',Vector3.new(0.9850,2.0000,1.3200),Vector3.new(-0.4975,1.0000,-0.1000)},
{'Out_MechaPilot_LegR','rbxassetid://114876901812019',Vector3.new(0.9850,2.0000,1.3200),Vector3.new(0.4975,1.0000,-0.1000)},
{'Out_MechaPilot_Torso','rbxassetid://100010621463392',Vector3.new(1.7600,2.1500,1.6150),Vector3.new(0.0000,3.0750,0.1775)},
{'Out_MechaPilot_Torso_Glow','rbxassetid://80374259906616',Vector3.new(1.6500,0.5000,0.3000),Vector3.new(0.0000,3.1500,0.8250)},
{'Out_VoidEraser_ArmL','rbxassetid://78044503566055',Vector3.new(1.5810,3.1564,1.7950),Vector3.new(-1.1731,2.4768,-0.3125)},
{'Out_VoidEraser_ArmL_Glow','rbxassetid://131580270415523',Vector3.new(1.0368,0.7248,0.9961),Vector3.new(-1.1542,3.0068,-1.0000)},
{'Out_VoidEraser_ArmR','rbxassetid://127770473125329',Vector3.new(1.0700,2.0800,1.1700),Vector3.new(1.3000,2.9600,0.0000)},
{'Out_VoidEraser_Cape','rbxassetid://105585704976084',Vector3.new(3.2000,3.3500,0.3000),Vector3.new(0.0000,2.2250,0.4500)},
{'Out_VoidEraser_Cape_Glow','rbxassetid://138789022408475',Vector3.new(1.0700,1.1200,0.0600),Vector3.new(0.0250,2.1000,0.6250)},
{'Out_VoidEraser_Head','rbxassetid://101534628111860',Vector3.new(2.5600,2.6213,2.4347),Vector3.new(0.0000,5.1606,0.0000)},
{'Out_VoidEraser_Head_Glow','rbxassetid://126977462036492',Vector3.new(2.1863,1.3000,2.1650),Vector3.new(0.0000,5.6300,0.0000)},
{'Out_VoidEraser_LegL','rbxassetid://79731269357825',Vector3.new(0.8900,2.0000,1.1300),Vector3.new(-0.4550,1.0000,-0.0400)},
{'Out_VoidEraser_LegR','rbxassetid://80534486241518',Vector3.new(0.8900,2.0000,1.1300),Vector3.new(0.4550,1.0000,-0.0400)},
{'Out_VoidEraser_Torso','rbxassetid://103197312502718',Vector3.new(3.2494,3.7650,1.8400),Vector3.new(0.0000,2.3975,0.0000)},
{'Out_VoidEraser_Torso_Glow','rbxassetid://115191381635316',Vector3.new(1.6400,2.4500,1.2700),Vector3.new(0.0000,2.2250,0.0050)},
}
local n,bad=0,{}
for _,d in P do
  local ok,mp=pcall(function() return AS:CreateMeshPartAsync(d[2]) end)
  if ok then mp.Name=d[1] mp.Size=d[3] mp:SetAttribute("Offset",CFrame.new(d[4])) mp.Anchored=true mp.CanCollide=false mp.CanQuery=false mp.CanTouch=false
    mp.TextureID="rbxassetid://115088728318740" mp.Parent=folder n+=1 else table.insert(bad,d[1]..":"..tostring(mp)) end
end
folder.Parent=assets
return n.." pieces "..table.concat(bad,"; ")
