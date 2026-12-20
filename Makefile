ROM = bin/temple.bin
PLANE = bin/temple_test.bin
PY = .venv/bin/python
SRC = $(wildcard src/*.asm src/*.inc)

all: $(ROM)

gen/stamp: tools/gen.py art/rooms.txt art/sprites.txt art/texts.txt art/dialogs.txt art/river.txt
	$(PY) tools/gen.py art gen
	@touch $@

# START_ROOM: 0 the nightclub (the game), 1 the plane (the build the older tests walk around in)
$(ROM): $(SRC) gen/stamp
	@mkdir -p bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=0 -DMAPSET=1 -o../bin/temple_maps1.bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=0 -DMAPSET=2 -o../bin/temple_maps2.bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=0 -DMAPSET=0 -o../$(ROM) -l../bin/temple.lst -s../bin/temple.sym
	$(PY) tools/splice.py $(ROM) 4=bin/temple_maps1.bin 7=bin/temple_maps2.bin
	@test `stat -c %s $(ROM)` -eq 32768 || { echo "ROM is not 32K"; exit 1; }

$(PLANE): $(SRC) gen/stamp
	cd src && dasm main.asm -f3 -DSTART_ROOM=21 -DMAPSET=1 -o../bin/temple_test_maps1.bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=21 -DMAPSET=2 -o../bin/temple_test_maps2.bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=21 -DMAPSET=0 -o../$(PLANE) -l../bin/temple_test.lst -s../bin/temple_test.sym
	$(PY) tools/splice.py $(PLANE) 4=bin/temple_test_maps1.bin 7=bin/temple_test_maps2.bin

run: $(ROM)
	stella -bs F4 $(ROM)

test: $(ROM) $(PLANE)
	$(PY) tools/crossbank.py
	$(PY) tools/branchcheck.py
	$(PY) tools/test.py

clean:
	rm -rf gen bin
