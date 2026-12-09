robotfight: main.b
	brim -o $@ main.b

run: robotfight
	./robotfight

clean:
	rm -f robotfight

.PHONY: run clean
