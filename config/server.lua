return {
    -- Bộ câu hỏi lý thuyết ô tô (B2)
    questions = {
        {
            id = 'car_seatbelt',
            prompt = 'Người ngồi trên xe ô tô bắt buộc phải thắt dây đai an toàn ở vị trí nào?',
            options = {
                'Chỉ người lái xe mới cần thắt dây đai an toàn.',
                'Người lái xe và người ngồi ở hàng ghế phía trước.',
                'Tại tất cả các vị trí ghế ngồi trên xe có trang bị dây đai an toàn.',
                'Chỉ cần thắt dây đai an toàn khi đi trên đường cao tốc.',
            },
            answer = 3,
        },
        {
            id = 'car_phone',
            prompt = 'Khi điều khiển xe ô tô tham gia giao thông đường bộ, người lái xe có được phép sử dụng điện thoại di động bằng tay không?',
            options = {
                'Được phép nếu xe đang chạy chậm trong khu đông dân cư.',
                'Không được dùng tay sử dụng điện thoại hoặc các thiết bị điện tử khác khi đang điều khiển xe chạy trên đường.',
                'Được phép nhắn tin nhanh khi đang dừng chờ đèn đỏ.',
                'Được phép nghe điện thoại bằng một tay nếu đường vắng.',
            },
            answer = 2,
        },
        {
            id = 'car_lane_change',
            prompt = 'Khi muốn chuyển làn đường trên đường có nhiều làn xe cùng chiều, người lái xe ô tô phải làm gì?',
            options = {
                'Bật tín hiệu báo trước (xi-nhan), quan sát bảo đảm an toàn và chỉ được chuyển làn ở những nơi cho phép.',
                'Đánh lái sang làn bên cạnh ngay khi thấy có khoảng trống rồi mới bật xi-nhan.',
                'Bấm còi liên tục để các xe phía sau nhường đường cho chuyển làn.',
                'Chuyển qua nhiều làn cùng một lúc để tiết kiệm thời gian.',
            },
            answer = 1,
        },
        {
            id = 'car_school_zone',
            prompt = 'Khi điều khiển xe ô tô đi qua khu vực trường học, bệnh viện hoặc nơi có trẻ em đang đi bộ, người lái xe cần xử lý thế nào?',
            options = {
                'Giữ nguyên tốc độ và bấm còi liên tục để mọi người tránh ra.',
                'Giảm tốc độ, chú ý quan sát và sẵn sàng phanh dừng lại nhường đường khi cần thiết.',
                'Tăng tốc để đi qua khu vực đó thật nhanh.',
                'Bật đèn pha (chiếu xa) để gây chú ý.',
            },
            answer = 2,
        },
        {
            id = 'car_emergency_vehicle',
            prompt = 'Khi gặp xe ưu tiên đang phát tín hiệu đi làm nhiệm vụ (xe chữa cháy, xe quân sự, xe công an, xe cứu thương...), người lái xe ô tô phải làm gì?',
            options = {
                'Tăng tốc độ chạy phía trước xe ưu tiên.',
                'Giảm tốc độ, đi sát lề đường bên phải hoặc dừng lại để nhường đường cho xe ưu tiên.',
                'Giữ nguyên làn đường hiện tại nếu xe mình đang đi đúng tốc độ tối đa.',
                'Dừng ngay giữa lòng đường để xe ưu tiên tự tìm lối tránh.',
            },
            answer = 2,
        },
        {
            id = 'car_hill_parking',
            prompt = 'Khi đỗ xe ô tô trên đoạn đường dốc, ngoài việc kéo phanh tay (hoặc cài phanh đỗ điện tử), người lái xe cần làm thêm thao tác nào để bảo đảm an toàn?',
            options = {
                'Về số 0 (số N) và tắt máy.',
                'Chèn bánh xe và đánh lái hướng bánh xe về phía lề đường (hoặc vỉa hè) để phòng trường hợp xe bị trôi.',
                'Bật đèn pha chiếu sáng liên tục.',
                'Hạ hết kính cửa sổ xuống.',
            },
            answer = 2,
        },
        {
            id = 'car_highway_merge',
            prompt = 'Khi điều khiển xe ô tô nhập vào đường cao tốc, người lái xe phải thực hiện quy tắc nào?',
            options = {
                'Lái thẳng ngay vào làn xe chạy tốc độ cao nhất.',
                'Phải có tín hiệu xin vào và phải nhường đường cho xe đang chạy trên đường cao tốc; chỉ nhập làn khi thấy an toàn.',
                'Dừng hẳn xe ở đầu làn tăng tốc chờ đến khi không còn bóng xe nào mới đi.',
                'Bấm còi báo hiệu để các xe trên cao tốc phải giảm tốc độ nhường mình.',
            },
            answer = 2,
        },
        {
            id = 'car_yellow_solid_line',
            prompt = 'Vạch kẻ đường màu vàng nét liền đơn phân chia hai chiều xe chạy ngược chiều có ý nghĩa gì?',
            options = {
                'Xe được phép đè vạch để vượt xe khác khi đường vắng.',
                'Xe không được lấn làn, không được đè lên vạch.',
                'Chỉ cấm xe tải đè vạch, xe con được phép đè vạch.',
                'Báo hiệu sắp đến trạm thu phí.',
            },
            answer = 2,
        },
        {
            id = 'car_night_glare',
            prompt = 'Khi điều khiển xe ô tô vào ban đêm, gặp xe đi ngược chiều đang bật đèn chiếu xa (đèn pha) làm chói mắt, người lái xe nên làm gì?',
            options = {
                'Bật lại đèn chiếu xa để chiếu thẳng vào xe đối diện.',
                'Chuyển sang đèn chiếu gần (đèn cốt), giảm tốc độ, không nhìn thẳng vào đèn xe đối diện mà nhìn chếch sang lề đường bên phải để giữ hướng lái.',
                'Nhắm mắt lại vài giây cho đến khi xe kia đi qua.',
                'Đánh lái gấp sang bên trái.',
            },
            answer = 2,
        },
        {
            id = 'car_documents',
            prompt = 'Giấy tờ nào sau đây người lái xe ô tô bắt buộc phải mang theo khi tham gia giao thông (hoặc xuất trình qua ứng dụng định danh điện tử theo quy định)?',
            options = {
                'Giấy phép lái xe phù hợp với loại xe đang điều khiển, chứng nhận đăng ký xe, giấy chứng nhận kiểm định an toàn kỹ thuật và bảo vệ môi trường, chứng nhận bảo hiểm bắt buộc trách nhiệm dân sự của chủ xe cơ giới.',
                'Chỉ cần mang theo căn cước công dân và sổ hộ khẩu.',
                'Chỉ cần mang theo giấy đăng ký xe, các giấy tờ khác không cần thiết.',
                'Hóa đơn mua bán xe và sổ bảo hành định kỳ.',
            },
            answer = 1,
        },
    },

    -- Bộ câu hỏi lý thuyết xe máy (A1)
    motorcycleQuestions = {
        {
            id = 'moto_alcohol',
            prompt = 'Hành vi nào dưới đây bị nghiêm cấm khi điều khiển xe mô tô tham gia giao thông đường bộ?',
            options = {
                'Giảm tốc độ và nhường đường cho người đi bộ qua đường tại vạch kẻ đường.',
                'Điều khiển xe khi trong máu hoặc hơi thở có nồng độ cồn.',
                'Bật đèn chiếu sáng phía trước khi đi qua hầm đường bộ hoặc thời tiết xấu.',
                'Đội mũ bảo hiểm cài quai đúng quy cách.',
            },
            answer = 2,
            critical = true,
        },
        {
            id = 'moto_a1_scope',
            prompt = 'Giấy phép lái xe hạng A1 cấp cho người lái xe điều khiển loại phương tiện nào?',
            options = {
                'Xe mô tô hai bánh có dung tích xi-lanh đến 125 cm³ hoặc công suất động cơ điện đến 11 kW.',
                'Xe mô tô hai bánh có dung tích xi-lanh trên 125 cm³ hoặc công suất động cơ điện trên 11 kW.',
                'Xe ô tô chở người đến 8 chỗ ngồi (không kể chỗ của người lái xe).',
                'Máy kéo có trọng tải đến 3.500 kg.',
            },
            answer = 1,
        },
        {
            id = 'moto_lane_position',
            prompt = 'Trên một chiều đường có vạch kẻ phân làn đường, người điều khiển xe mô tô phải đi như thế nào?',
            options = {
                'Đi ở bất kỳ làn đường nào miễn thấy trống.',
                'Điều khiển xe đi trên làn đường bên phải trong cùng (trừ trường hợp luật quy định khác).',
                'Đi sát mép dải phân cách bên trái để dễ vượt xe khác.',
                'Dừng lại bật đèn cảnh báo trước khi chuyển làn bất kỳ.',
            },
            answer = 2,
        },
        {
            id = 'moto_overtake_signal',
            prompt = 'Khi muốn vượt xe phía trước, người điều khiển xe mô tô phải báo hiệu bằng cách nào?',
            options = {
                'Tăng ga đột ngột và lách sang phải.',
                'Báo hiệu bằng đèn chiếu sáng phía trước hoặc còi (phù hợp khu vực cho phép dùng còi).',
                'Ra hiệu bằng tay trái giơ thẳng lên cao.',
                'Không cần báo hiệu nếu đường rộng.',
            },
            answer = 2,
        },
        {
            id = 'moto_towing_prohibited',
            prompt = 'Người điều khiển xe mô tô có được phép kéo, đẩy xe khác hoặc vật khác trên đường không?',
            options = {
                'Được phép nếu xe kia bị hỏng nhẹ và đi sát lề đường.',
                'Được phép nếu người ngồi sau giữ chặt xe bên cạnh.',
                'Không được phép.',
                'Chỉ được phép vào ban đêm khi ít xe qua lại.',
            },
            answer = 3,
            critical = true,
        },
        {
            id = 'moto_bad_weather',
            prompt = 'Khi gặp trời mưa lớn, mặt đường trơn trượt hoặc sương mù làm hạn chế tầm nhìn, người lái xe phải làm gì?',
            options = {
                'Tăng tốc độ để nhanh chóng rời khỏi khu vực thời tiết xấu.',
                'Quan sát kỹ, giảm tốc độ hoặc dừng lại ở nơi an toàn để bảo đảm an toàn giao thông.',
                'Tắt đèn chiếu sáng để tránh chói mắt người đối diện.',
                'Đi sát vào xe lớn phía trước để chắn gió mưa.',
            },
            answer = 2,
        },
        {
            id = 'moto_prohibition_sign',
            prompt = 'Biển báo hình tròn, viền đỏ, nền trắng, có hình vẽ màu đen bên trong thuộc nhóm biển báo nào?',
            options = {
                'Biển báo nguy hiểm.',
                'Biển báo cấm.',
                'Biển hiệu lệnh.',
                'Biển chỉ dẫn.',
            },
            answer = 2,
        },
        {
            id = 'moto_braking',
            prompt = 'Để giảm tốc độ xe mô tô an toàn, người lái xe nên phối hợp phanh như thế nào?',
            options = {
                'Chỉ bóp thật mạnh phanh trước.',
                'Chỉ đạp thật mạnh phanh sau.',
                'Giảm ga và phối hợp phanh trước, phanh sau nhịp nhàng, tránh phanh gấp khi đang ôm cua hoặc đường trơn.',
                'Bóp ly hợp (côn) và tắt máy khi xuống dốc.',
            },
            answer = 3,
        },
        {
            id = 'moto_roundabout',
            prompt = 'Tại nơi đường giao nhau có báo hiệu đi theo vòng xuyến, người lái xe phải nhường đường cho xe nào?',
            options = {
                'Nhường đường cho xe đi từ bên phải.',
                'Nhường đường cho xe đi từ bên trái.',
                'Không cần nhường đường, xe nào vào trước đi trước.',
                'Nhường đường cho xe có dung tích xi-lanh nhỏ hơn.',
            },
            answer = 2,
        },
        {
            id = 'moto_traffic_culture',
            prompt = 'Người điều khiển xe mô tô tham gia giao thông có văn hóa thể hiện rõ nhất ở hành vi nào?',
            options = {
                'Phóng nhanh, giành đường khi đèn tín hiệu sắp chuyển đỏ.',
                'Bấm còi inh ỏi liên tục để hối thúc xe phía trước.',
                'Chấp hành nghiêm quy tắc giao thông, nhường nhịn và giữ khoảng cách an toàn với các phương tiện khác.',
                'Đỗ xe chiếm hết phần đường dành cho người đi bộ.',
            },
            answer = 3,
        },
    },
}
