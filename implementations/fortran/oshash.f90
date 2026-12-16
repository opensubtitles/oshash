! OpenSubtitles Hash (OSHash) v2.0.0 - Fortran implementation.
! Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)
program oshash
    implicit none
    integer, parameter :: chunk_size = 65536
    integer(8) :: hash, fsize
    integer :: u, ios
    character(len=256) :: filepath

    if (command_argument_count() < 1) then
        write(0, '(A)') 'Usage: oshash <file>'
        stop 1
    end if
    call get_command_argument(1, filepath)

    ! Get file size
    inquire(file=trim(filepath), size=fsize)
    hash = fsize

    open(newunit=u, file=trim(filepath), access='stream', form='unformatted', &
         status='old', iostat=ios)
    if (ios /= 0) then
        write(0, '(A)') 'Error opening file'
        stop 1
    end if

    if (fsize < 2 * chunk_size) call fail('File too small: minimum is 131072 bytes')

    call add_chunk(1_8)                       ! first 64KB
    call add_chunk(fsize - chunk_size + 1)    ! last 64KB

    close(u)

    ! Both chunks summed to zero: the file has a size but no contents
    if (hash == fsize) then
        call fail('Placeholder file: has a size but no contents')
    end if

    ! Print hash - Fortran outputs uppercase hex, convert via ichar trick
    block
        character(len=16) :: hex_str
        integer :: j
        write(hex_str, '(Z16.16)') hash
        do j = 1, 16
            if (ichar(hex_str(j:j)) >= ichar('A') .and. ichar(hex_str(j:j)) <= ichar('F')) then
                hex_str(j:j) = char(ichar(hex_str(j:j)) + 32)
            end if
        end do
        write(*, '(A)') hex_str
    end block

contains

    subroutine fail(message)
        character(len=*), intent(in) :: message
        write(0, '(A)') message
        stop 1
    end subroutine fail

    ! Add the 64KB chunk at (1-based) pos to the hash
    subroutine add_chunk(pos)
        integer(8), intent(in) :: pos
        integer(8) :: words(chunk_size / 8)
        integer :: i

        read(u, pos=pos, iostat=ios) words
        if (ios /= 0) call fail('Short read: could not read a full 64 KB chunk')
        if (all(words == words(1))) &
            call fail('Placeholder file: first or last 64 KB is one repeated pattern')
        do i = 1, size(words)
            hash = hash + words(i)
        end do
    end subroutine add_chunk
end program oshash
