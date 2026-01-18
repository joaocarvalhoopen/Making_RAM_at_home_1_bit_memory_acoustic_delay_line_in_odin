all:
	odin build . -out:making_RAM_at_home_1_bit_memory_acoustic_delay_line_in_odin.exe -o:speed

clean:
	rm -f making_RAM_at_home_1_bit_memory_acoustic_delay_line_in_odin.exe

run:
	./making_RAM_at_home_1_bit_memory_acoustic_delay_line_in_odin.exe
