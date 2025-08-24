	.file	"countbinary.c"
	.text
#APP
	.globl __start       
	__start:             
	li.w $sp, 0x80780000 
	addi.w $sp, $sp, -4  
	st.w $ra, $sp, 0     
	bl main              
	ld.w $ra, $sp, 0     
	addi.w $sp, $sp, 4   
	jr $ra               
	
#NO_APP
	.section	.text,"ax",@progbits
	.align	2
	.align	4
	.globl	main
	.type	main, @function
main:
	lu12i.w	$r14,-2143289344>>12			# 0xffffffff80400000
	ld.w	$r14,$r14,0
	lu12i.w	$r13,-2143289344>>12			# 0xffffffff80400000
	or	$r12,$r0,$r0
	lu12i.w	$r6,-2140143616>>12			# 0xffffffff80700000
	.align	4,54525952,4
.L10:
	ld.w	$r5,$r13,0
	ld.w	$r4,$r13,4
	ld.w	$r20,$r13,8
	ld.w	$r19,$r13,12
	ld.w	$r18,$r13,16
	ld.w	$r17,$r13,20
	xor	$r5,$r14,$r5
	xor	$r4,$r14,$r4
	sltui	$r5,$r5,1
	xor	$r20,$r20,$r14
	sltui	$r4,$r4,1
	add.w	$r12,$r12,$r5
	ld.w	$r16,$r13,24
	ld.w	$r15,$r13,28
	xor	$r19,$r14,$r19
	sltui	$r20,$r20,1
	add.w	$r12,$r12,$r4
	sltui	$r19,$r19,1
	xor	$r18,$r14,$r18
	add.w	$r12,$r12,$r20
	xor	$r17,$r14,$r17
	sltui	$r18,$r18,1
	add.w	$r12,$r12,$r19
	xor	$r16,$r14,$r16
	sltui	$r17,$r17,1
	add.w	$r12,$r12,$r18
	sltui	$r16,$r16,1
	xor	$r15,$r14,$r15
	add.w	$r12,$r12,$r17
	sltui	$r15,$r15,1
	add.w	$r12,$r12,$r16
	addi.w	$r13,$r13,32
	add.w	$r12,$r12,$r15
	bne	$r13,$r6,.L10
	st.w	$r12,$r13,0
	or	$r4,$r0,$r0
	jr	$r1
	.size	main, .-main
	.ident	"GCC: (LoongArch GNU toolchain LA32 v2.0 (20230903)) 8.3.0"
	.section	.note.GNU-stack,"",@progbits