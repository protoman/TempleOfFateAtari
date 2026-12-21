ROM = bin/temple.bin
PLANE = bin/temple_test.bin
PY = .venv/bin/python
SRC = $(wildcard src/*.asm src/*.inc)

all: $(ROM)

# The other TV standards: bin/temple_pal.bin (312 lines, 50 Hz, PAL colours) and bin/temple_pal60.bin (262 lines, 60 Hz, PAL
# colours: for a PAL console that does 60 Hz, or Stella with -format PAL60). make pal builds both.
pal: bin/temple_pal.bin bin/temple_pal60.bin
bin/temple_pal.bin: TV = 1
bin/temple_pal60.bin: TV = 2
bin/temple_pal.bin bin/temple_pal60.bin: $(SRC) gen/stamp
	@mkdir -p bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=0 -DTV=$(TV) -DMAPSET=1 -o../bin/$(basename $(@F))_maps1.bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=0 -DTV=$(TV) -DMAPSET=2 -o../bin/$(basename $(@F))_maps2.bin
	cd src && dasm main.asm -f3 -DSTART_ROOM=0 -DTV=$(TV) -DMAPSET=0 -o../$@ -l../bin/$(basename $(@F)).lst -s../bin/$(basename $(@F)).sym
	$(PY) tools/splice.py $@ 4=bin/$(basename $(@F))_maps1.bin 7=bin/$(basename $(@F))_maps2.bin
	@test `stat -c %s $@` -eq 32768 || { echo "ROM is not 32K"; exit 1; }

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

run-pal: bin/temple_pal.bin
	stella -bs F4 -format PAL bin/temple_pal.bin

run-pal60: bin/temple_pal60.bin
	stella -bs F4 -format PAL60 bin/temple_pal60.bin

run: $(ROM)
	stella -bs F4 $(ROM)

test: $(ROM) $(PLANE) pal
	$(PY) tools/crossbank.py
	$(PY) tools/branchcheck.py
	$(PY) tools/test.py

# the whole suite on the PAL60 build (it has the NTSC timing, so the tests mean the same): TEMPLE_ROM is what tools/emu.py loads
# release/: the three games under their real names (bin/ keeps the intermediate builds, the test ROMs and the listings)
release: $(ROM) bin/temple_pal.bin bin/temple_pal60.bin
	@mkdir -p release
	cp $(ROM) release/temple_of_fate_ntsc.bin
	cp bin/temple_pal.bin release/temple_of_fate_pal.bin
	cp bin/temple_pal60.bin release/temple_of_fate_pal60.bin
	@cd release && sha256sum *.bin > SHA256SUMS && cat SHA256SUMS

test-pal60: bin/temple_pal60.bin
	TEMPLE_ROM=bin/temple_pal60.bin $(PY) tools/test.py

clean:
	rm -rf gen bin
