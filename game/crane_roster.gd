extends RefCounted

# Ordered regional roster. IDs in the simulation are dense: cities, then sects.
# Keys identify the order in saves. A reordered roster requires a new game.
# The port and the northern town have authored streets. Other towns use the inland plan.
const CITIES := [
	{"key":"white", "specialty":"Лечебные пилюли", "name":"Белый Журавль", "from":"Белого Журавля", "color":Color("e2d9be"),
		"capacity":50, "treasury":1600, "funds":1750, "smith":"Ли Тун", "keepers":["Лян Су","Тан Жун"],
		"portal":Vector2(24672,85598), "post":Vector2(24698,85460), "work":"Плетёт корзины на вывоз", "statue":Color.WHITE, "market":0, "mine":0},
	{"key":"black", "specialty":"Духовное железо", "product":0, "name":"Чёрный Журавль", "from":"Чёрного Журавля", "color":Color("c29a71"),
		"capacity":90, "treasury":2600, "funds":8400, "smith":"Сун Ган", "keepers":["Цяо Шань","Юй Линь"],
		"portal":Vector2(33300,70800), "post":Vector2(33200,71000), "work":"Шьёт дорожные сумки на вывоз", "statue":Color("969586"), "market":1, "mine":1},
	{"key":"jade", "specialty":"Духовные камни", "product":1, "vein":5, "name":"Нефритовый Журавль", "from":"Нефритового Журавля", "color":Color("7cd8b5"),
		"capacity":60, "treasury":2100, "funds":5600, "smith":"Чжоу Е", "keepers":["Сунь Жун","Ло Цзин"],
		"portal":Vector2(21700,77900), "post":Vector2(22100,78030), "work":"Шлифует нефрит на вывоз", "statue":Color("85cbb3"), "market":2, "mine":2,
		"tavern":"Таверна «Зелёный чай»", "staff":["Шэнь Юй","Лин Чжи","Тао Вэнь","Фан Хэ"]},
	{"key":"copper", "specialty":"Плавка духовного железа", "product":0, "name":"Медный Журавль", "from":"Медного Журавля", "color":Color("d69167"),
		"capacity":75, "treasury":3200, "funds":6100, "smith":"Ма Гун", "keepers":["Лэй Бо","Лэй Лин"],
		"portal":Vector2(24400,76300), "post":Vector2(24400,76365), "work":"Отливает пряжки на вывоз", "statue":Color("d69167"), "market":1, "mine":6,
		"tavern":"Таверна «Медная чаша»", "staff":["Ма Юй","Ма Чжи","Ма Вэнь","Ма Хэ"]},
	{"key":"silver", "specialty":"Огранка духовных камней", "product":1, "vein":7, "name":"Серебряный Журавль", "from":"Серебряного Журавля", "color":Color("b8c5db"),
		"capacity":65, "treasury":2350, "funds":5200, "smith":"Хэ Син", "keepers":["Тао Нин","Тао Юй"],
		"portal":Vector2(30500,69500), "post":Vector2(30500,69565), "work":"Гранит камни на вывоз", "statue":Color("b8c5db"), "market":2, "mine":7,
		"tavern":"Таверна «Серебряный ключ»", "staff":["Хэ Фэн","Хэ И","Гао Бо","Гао Жун"]},
	{"key":"azure", "specialty":"Духовное железо и травы", "product":0, "name":"Лазурный Журавль", "from":"Лазурного Журавля", "color":Color("83c9f3"),
		"capacity":55, "treasury":2200, "funds":4900, "smith":"Фу Чжэн", "keepers":["Лань Мин","Цзи Хун"],
		"portal":Vector2(26100,80800), "post":Vector2(26100,80865), "work":"Сушит лекарственные травы", "statue":Color("83c9f3"), "market":2, "mine":8,
		"tavern":"Таверна «Синяя птица»", "staff":["Се Юн","Се Линь","Цзи Жань","Фу Янь"]},
]
const SECTS := [
	{"key":"branches", "name":"Секта Трёх Ветвей", "court":Vector2(20100,71600), "silver":15000, "mine":3},
	{"key":"crimson", "name":"Секта Багровой Звезды", "court":Vector2(27100,65700), "silver":12000, "mine":4},
	{"key":"cloud", "name":"Секта Облачного Пути", "court":Vector2(21800,69600), "silver":9000, "mine":9,
		"manuals":[5], "color":Color("86ccf1"), "founders":[
			["Юй Чжан",&"sect_head",25,Vector2(0,-5)],["Юй Чэнь",&"mentor",16,Vector2(4,4)],
			["Юй Бо",&"smith",12,Vector2(-5,3)],["Юй Вэй",&"disciple",9,Vector2(3,-2)],
			["Юй Хун",&"disciple",7,Vector2(-3,4)],["Юй Мэй",&"disciple",8,Vector2(4,7)],
			["Юй Шэн",&"elder",20,Vector2(-6,-4)],["Лань Ань",&"disciple",10,Vector2(7,-1)]]},
	{"key":"water", "name":"Секта Тихой Воды", "court":Vector2(22000,69400), "silver":0, "mine":9,
		"manuals":[4], "color":Color("72dbdd"), "vacant":true, "founders":[]},
	{"key":"pine", "name":"Секта Огненной Сосны", "court":Vector2(19850,71800), "silver":10200, "mine":3,
		"manuals":[3], "color":Color("ffb879"), "founders":[
			["Ся Жун",&"sect_head",26,Vector2(0,-6)],["Ся Хуань",&"elder",19,Vector2(-6,-3)],
			["Бай Юн",&"mentor",16,Vector2(5,-3)],["Чан Бо",&"smith",12,Vector2(-6,4)],
			["Хань Чу",&"disciple",11,Vector2(3,3)],["Яо Ли",&"disciple",7,Vector2(-2,3)],
			["Шэн Юэ",&"disciple",9,Vector2(-3,6)],["Гу Сян",&"disciple",8,Vector2(5,6)]]},
]
