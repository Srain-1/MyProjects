import os
base = os.getcwd()
format = 'UDZO'
size = '32M'
files = [os.path.join(base,'智能体岛')]
symlinks = {'Applications':'/Applications'}
icon = os.path.join(base,'智能体岛/智能体岛.app/Contents/Resources/Island.icns')
background = os.path.join(base,'Install.png')
window_rect = ((170,130),(640,390))
icon_locations = {'智能体岛':(168,196),'Applications':(472,196)}
icon_size = 108
text_size = 14
show_icon_preview = True
